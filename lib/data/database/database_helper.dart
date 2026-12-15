import "package:flutter/foundation.dart";
import "package:sqflite/sqflite.dart";
import "package:path/path.dart";

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  /// Nama file database. Default produksi selalu "motocare.db"; hanya diubah
  /// oleh test agar tiap file test memakai database terpisah (menghindari
  /// SQLITE_LOCKED saat `flutter test` menjalankan file test secara paralel).
  static String _databaseFileName = "motocare.db";

  DatabaseHelper._init();

  /// Khusus test: arahkan helper ke file database terpisah per file test.
  /// Produksi tidak pernah memanggil method ini sehingga nama file tetap
  /// "motocare.db" dan data pengguna tidak terpengaruh.
  @visibleForTesting
  static void setDatabaseFileNameForTest(String fileName) {
    if (_database != null) {
      throw StateError(
        "Tutup database terlebih dahulu sebelum mengganti nama file.",
      );
    }
    _databaseFileName = fileName;
  }

  /// Path file database SQLite (motocare.db).
  Future<String> get databasePath async {
    final dbPath = await getDatabasesPath();
    return join(dbPath, _databaseFileName);
  }

  /// Tutup database dan kosongkan handle cache. Wajib dipanggil sebelum
  /// menyalin/mengganti file database agar tidak ada handle terbuka.
  Future<void> closeDatabase() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }

  /// Buka ulang database setelah ditutup (setelah backup/restore).
  Future<Database> reopenDatabase() async {
    if (_database != null) return _database!;
    _database = await _initDB(_databaseFileName);
    return _database!;
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB(_databaseFileName);
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 13,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onConfigure: _onConfigure,
    );
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute("PRAGMA foreign_keys = ON");
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute("""
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        password_salt TEXT,
        recovery_code TEXT,
        roles TEXT NOT NULL DEFAULT 'user',
        created_at TEXT NOT NULL,
        failed_attempts INTEGER NOT NULL DEFAULT 0,
        last_failed_at TEXT
      )
    """);

    await db.execute("""
      CREATE TABLE maintenance_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        motorcycle_id TEXT,
        service_type TEXT NOT NULL,
        title TEXT,
        service_date TEXT NOT NULL,
        odometer INTEGER NOT NULL,
        cost INTEGER NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    """);

    await db.execute("""
      CREATE TABLE inventory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_name TEXT NOT NULL,
        category TEXT NOT NULL,
        item_code TEXT NOT NULL,
        stock INTEGER NOT NULL DEFAULT 0,
        minimum_stock INTEGER NOT NULL DEFAULT 0,
        selling_price INTEGER NOT NULL DEFAULT 0,
        buying_price INTEGER NOT NULL DEFAULT 0,
        description TEXT,
        owner_id INTEGER NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE CASCADE
      )
    """);

    await db.execute("""
      CREATE TABLE stock_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        inventory_id INTEGER NOT NULL,
        owner_id INTEGER NOT NULL,
        transaction_type TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        transaction_date TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (inventory_id) REFERENCES inventory (id) ON DELETE CASCADE,
        FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE CASCADE
      )
    """);

    await db.execute(
      "CREATE INDEX idx_mr_user ON maintenance_records(user_id)",
    );
    await db.execute(
      "CREATE INDEX idx_transactions_inventory ON stock_transactions(inventory_id)",
    );
    await db.execute(
      "CREATE INDEX idx_transactions_owner ON stock_transactions(owner_id)",
    );

    await db.execute("""
      CREATE TABLE reminders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        motorcycle_id TEXT,
        title TEXT NOT NULL,
        description TEXT,
        target_date TEXT,
        target_odometer INTEGER,
        status TEXT NOT NULL DEFAULT 'Akan Datang',
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    """);

    await db.execute("""
      CREATE TABLE reports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        report_type TEXT NOT NULL,
        file_path TEXT NOT NULL,
        created_at TEXT NOT NULL,
        start_date TEXT,
        end_date TEXT,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    """);

    // Tahap 1: user_devices (Device Recovery). Lihat catatan di _onUpgrade
    // (oldVersion < 11) untuk penjelasan kolom.
    await db.execute("""
      CREATE TABLE user_devices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        device_name TEXT NOT NULL,
        device_fingerprint TEXT NOT NULL,
        keystore_alias TEXT NOT NULL UNIQUE,
        encrypted_recovery_secret TEXT NOT NULL,
        recovery_code_hash TEXT,
        created_at TEXT NOT NULL,
        is_revoked INTEGER NOT NULL DEFAULT 0,
        failed_attempts INTEGER NOT NULL DEFAULT 0,
        last_failed_at TEXT,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    """);
    await db.execute(
      "CREATE INDEX idx_user_devices_user ON user_devices(user_id)",
    );
    await db.execute(
      "CREATE INDEX idx_user_devices_alias ON user_devices(keystore_alias)",
    );
    await db.execute(
      "CREATE INDEX idx_user_devices_fingerprint ON user_devices(device_fingerprint)",
    );
  }

  Future<void> _migrateInventoryToV6(Database db) async {
    final tableCheck = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='inventory'",
    );
    if (tableCheck.isEmpty) {
      await db.execute("""
        CREATE TABLE inventory (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          item_name TEXT NOT NULL,
          category TEXT NOT NULL,
          item_code TEXT NOT NULL,
          stock INTEGER NOT NULL DEFAULT 0,
          minimum_stock INTEGER NOT NULL DEFAULT 0,
          selling_price INTEGER NOT NULL DEFAULT 0,
          description TEXT,
          owner_id INTEGER NOT NULL,
          is_archived INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT,
          FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE CASCADE
        )
      """);
      return;
    }

    final cols = await db.rawQuery("PRAGMA table_info(inventory)");
    final colNames = cols.map((r) => r["name"] as String).toSet();

    // Sudah skema v6 lengkap: cukup pastikan kolom description ada.
    if (colNames.contains("item_code") &&
        colNames.contains("item_name") &&
        colNames.contains("category") &&
        colNames.contains("stock") &&
        colNames.contains("minimum_stock") &&
        colNames.contains("selling_price")) {
      if (!colNames.contains("description")) {
        await db.execute("ALTER TABLE inventory ADD COLUMN description TEXT");
      }
      return;
    }

    // Rebuild tabel secara aman (tanpa menghapus data).
    await db.execute("""
      CREATE TABLE inventory_new (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_name TEXT NOT NULL,
        category TEXT NOT NULL,
        item_code TEXT NOT NULL,
        stock INTEGER NOT NULL DEFAULT 0,
        minimum_stock INTEGER NOT NULL DEFAULT 0,
        selling_price INTEGER NOT NULL DEFAULT 0,
        description TEXT,
        owner_id INTEGER NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE CASCADE
      )
    """);

    String expr(String preferred, String fallback) =>
        colNames.contains(preferred) ? preferred : fallback;

    final itemNameExpr = expr(
      "item_name",
      colNames.contains("name") ? "name" : "''",
    );
    final categoryExpr = expr("category", "'Lainnya'");
    final itemCodeExpr = colNames.contains("item_code")
        ? "item_code"
        : (colNames.contains("name") ? "name || '-' || id" : "'ITEM-' || id");
    final stockExpr = expr(
      "stock",
      colNames.contains("quantity") ? "quantity" : "0",
    );
    final minStockExpr = expr(
      "minimum_stock",
      colNames.contains("min_stock") ? "min_stock" : "0",
    );
    final sellingPriceExpr = expr("selling_price", "0");
    final descriptionExpr = expr("description", "NULL");
    final isArchivedExpr = expr("is_archived", "0");
    final createdAtExpr = expr("created_at", "datetime('now')");
    final updatedAtExpr = expr("updated_at", "NULL");

    await db.execute("""
      INSERT INTO inventory_new (
        id, item_name, category, item_code, stock, minimum_stock,
        selling_price, description, owner_id, is_archived, created_at, updated_at
      )
      SELECT
        id, $itemNameExpr, $categoryExpr, $itemCodeExpr, $stockExpr, $minStockExpr,
        $sellingPriceExpr, $descriptionExpr, owner_id, $isArchivedExpr, $createdAtExpr, $updatedAtExpr
      FROM inventory
    """);

    await db.execute("DROP TABLE inventory");
    await db.execute("ALTER TABLE inventory_new RENAME TO inventory");
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Check if inventory table exists before adding column
      final result1 = await db.rawQuery("PRAGMA table_info(inventory)");
      final columns1 = result1.map((row) => row["name"] as String).toList();
      if (columns1.contains("is_archived")) {
        // Column already exists, skip
      } else {
        await db.execute(
          "ALTER TABLE inventory ADD COLUMN is_archived INTEGER NOT NULL DEFAULT 0",
        );
      }
    }
    if (oldVersion < 3) {
      // Non-destructive migration: add odometer column if missing
      final result2 = await db.rawQuery(
        "PRAGMA table_info(maintenance_records)",
      );
      final columns2 = result2.map((row) => row["name"] as String).toList();
      if (!columns2.contains("odometer")) {
        await db.execute(
          "ALTER TABLE maintenance_records ADD COLUMN odometer INTEGER NOT NULL DEFAULT 0",
        );
      }
    }
    if (oldVersion < 4) {
      // Non-destructive migration: create reminders table if not exists
      final result3 = await db.rawQuery("PRAGMA table_info(reminders)");
      final columns3 = result3.map((row) => row["name"] as String).toList();
      if (!columns3.contains("id")) {
        await db.execute("""
          CREATE TABLE reminders (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            title TEXT NOT NULL,
            description TEXT,
            target_date TEXT,
            target_odometer INTEGER,
            status TEXT NOT NULL DEFAULT 'Akan Datang',
            created_at TEXT NOT NULL,
            FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
          )
        """);
      }
    }
    if (oldVersion < 5) {
      final result4 = await db.rawQuery("PRAGMA table_info(reports)");
      final columns4 = result4.map((row) => row["name"] as String).toList();
      if (!columns4.contains("id")) {
        await db.execute("""
          CREATE TABLE reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            title TEXT NOT NULL,
            report_type TEXT NOT NULL,
            file_path TEXT NOT NULL,
            created_at TEXT NOT NULL,
            start_date TEXT,
            end_date TEXT,
            FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
          )
        """);
      }
    }
    if (oldVersion < 6) {
      await _migrateInventoryToV6(db);
    }
    if (oldVersion < 7) {
      // Migration from v6 to v7: add title column to maintenance_records if missing.
      final result6 = await db.rawQuery(
        "PRAGMA table_info(maintenance_records)",
      );
      final columns6 = result6.map((r) => r["name"] as String).toSet();
      if (!columns6.contains("title")) {
        await db.execute(
          "ALTER TABLE maintenance_records ADD COLUMN title TEXT",
        );
      }
    }
    if (oldVersion < 8) {
      // Inventory: add buying_price column
      final invCols = await db.rawQuery("PRAGMA table_info(inventory)");
      final invColNames = invCols.map((r) => r["name"] as String).toSet();
      if (!invColNames.contains("buying_price")) {
        await db.execute(
          "ALTER TABLE inventory ADD COLUMN buying_price INTEGER NOT NULL DEFAULT 0",
        );
      }
      // Users: migrate from single role column to roles column (comma-separated)
      final userCols = await db.rawQuery("PRAGMA table_info(users)");
      final userColNames = userCols.map((r) => r["name"] as String).toSet();
      if (!userColNames.contains("roles") && userColNames.contains("role")) {
        await db.execute(
          "ALTER TABLE users ADD COLUMN roles TEXT NOT NULL DEFAULT 'user'",
        );
        // Copy existing role values to roles
        await db.execute("UPDATE users SET roles = role");
        // SQLite doesn't support DROP COLUMN on older versions; keep 'role' column but unused
      } else if (!userColNames.contains("roles")) {
        await db.execute(
          "ALTER TABLE users ADD COLUMN roles TEXT NOT NULL DEFAULT 'user'",
        );
      }
    }
    if (oldVersion < 9) {
      // Users: tambah kolom password_salt untuk mendukung bcrypt (salt unik per user).
      // Kolom nullable agar akun lama (SHA-256 tanpa salt) tetap bisa login,
      // lalu di-upgrade otomatis ke bcrypt saat login pertama berhasil.
      final userCols9 = await db.rawQuery("PRAGMA table_info(users)");
      final userColNames9 = userCols9.map((r) => r["name"] as String).toSet();
      if (!userColNames9.contains("password_salt")) {
        await db.execute("ALTER TABLE users ADD COLUMN password_salt TEXT");
      }
    }
    if (oldVersion < 11) {
      // Tahap 1: tabel user_devices untuk Device Recovery.
      // Satu akun (user_id) dapat punya beberapa perangkat. Setiap perangkat
      // punya Recovery Code hash (recovery_code_hash) dan kunci Android
      // Keystore sendiri (keystore_alias). encrypted_recovery_secret adalah
      // payload terenkripsi RSA-OAEP(SHA-256) hasil enkripsi publik kunci
      // perangkat — private key tidak pernah keluar dari Keystore.
      final deviceTable = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='user_devices'",
      );
      if (deviceTable.isEmpty) {
        await db.execute("""
          CREATE TABLE user_devices (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            device_name TEXT NOT NULL,
            device_fingerprint TEXT NOT NULL,
            keystore_alias TEXT NOT NULL UNIQUE,
            encrypted_recovery_secret TEXT NOT NULL,
            recovery_code_hash TEXT,
            created_at TEXT NOT NULL,
            is_revoked INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
          )
        """);
        await db.execute(
          "CREATE INDEX idx_user_devices_user ON user_devices(user_id)",
        );
        await db.execute(
          "CREATE INDEX idx_user_devices_alias ON user_devices(keystore_alias)",
        );
        await db.execute(
          "CREATE INDEX idx_user_devices_fingerprint ON user_devices(device_fingerprint)",
        );
      }
    }
    if (oldVersion < 12) {
      // Rate limiting untuk recovery code (akun & perangkat).
      // Mencegah brute-force: 3x gagal => terkunci 5 menit.
      // Non-destructive: hanya menambah kolom, tidak mengubah/hapus data.
      // Guard PRAGMA table_info supaya aman dijalankan berulang (idempotent)
      // dan tidak error "duplicate column name" bila kolom sudah ada
      // (mis. akun yang migrasi sebagian tadi atau DB dibuat ulang).
      final userCols12 = (await db.rawQuery("PRAGMA table_info(users)"))
          .map((r) => r["name"] as String)
          .toSet();
      if (!userCols12.contains("failed_attempts")) {
        await db.execute(
          "ALTER TABLE users ADD COLUMN failed_attempts INTEGER NOT NULL DEFAULT 0",
        );
      }
      if (!userCols12.contains("last_failed_at")) {
        await db.execute("ALTER TABLE users ADD COLUMN last_failed_at TEXT");
      }

      final deviceTable12 = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='user_devices'",
      );
      if (deviceTable12.isNotEmpty) {
        final deviceCols12 = (await db.rawQuery(
          "PRAGMA table_info(user_devices)",
        )).map((r) => r["name"] as String).toSet();
        if (!deviceCols12.contains("failed_attempts")) {
          await db.execute(
            "ALTER TABLE user_devices ADD COLUMN failed_attempts INTEGER NOT NULL DEFAULT 0",
          );
        }
        if (!deviceCols12.contains("last_failed_at")) {
          await db.execute(
            "ALTER TABLE user_devices ADD COLUMN last_failed_at TEXT",
          );
        }
      }
    }
    if (oldVersion < 13) {
      final mrTable = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='maintenance_records'",
      );
      if (mrTable.isNotEmpty) {
        final mrCols13 = (await db.rawQuery(
          "PRAGMA table_info(maintenance_records)",
        )).map((r) => r["name"] as String).toSet();
        if (!mrCols13.contains("motorcycle_id")) {
          await db.execute(
            "ALTER TABLE maintenance_records ADD COLUMN motorcycle_id TEXT",
          );
        }
      }

      final remTable = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='reminders'",
      );
      if (remTable.isNotEmpty) {
        final remCols13 = (await db.rawQuery(
          "PRAGMA table_info(reminders)",
        )).map((r) => r["name"] as String).toSet();
        if (!remCols13.contains("motorcycle_id")) {
          await db.execute(
            "ALTER TABLE reminders ADD COLUMN motorcycle_id TEXT",
          );
        }
      }
    }
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }
}
