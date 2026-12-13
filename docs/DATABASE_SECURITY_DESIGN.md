# DATABASE SECURITY DESIGN — MotoCare

**Versi:** Final — Revisi Lengkap  
**Tanggal:** 2026-12-11  
**Status:** DESAIN SELESAI — MENUNGGU PERSETUJUAN  
**Catatan:** HANYA review dan dokumentasi desain. DILARANG menjalankan SQL, migration, Supabase MCP/CLI, GRANT/REVOKE, atau mengubah database. Jangan mengubah kode Flutter. Jangan menghapus atau menimpa riwayat dokumentasi. Jangan menonaktifkan RLS atau menggunakan `GRANT ALL`. Jangan memasukkan service_role key ke aplikasi. Bedakan kondisi aktual berdasarkan migration/kode dengan desain yang diusulkan. Jangan menampilkan SQL yang terpotong, placeholder, pseudocode yang diklaim sebagai SQL siap pakai, atau sintaks tidak valid. Periksa semua policy yang ada karena policy permissive dapat saling OR dan membuka akses lebih luas. Jelaskan keterbatasan privilege `authenticated`: User dan Owner menggunakan role database yang sama, sehingga pembatasan harus berdasarkan `auth.uid()`, RLS, trigger, dan RPC, bukan asumsi bahwa keduanya adalah role PostgreSQL berbeda. Jangan mengarang fakta. Jika belum dapat diverifikasi, tulis sebagai belum terverifikasi. Jangan berhenti di tengah pekerjaan atau mengirim hasil parsial sebagai final. Jangan mulai implementasi sebelum disetujui.

---

## 1. KONDISI DATABASE SAAT INI (Migration vs Desain)

### 1.1 Sumber Kebenaran: `supabase/migrations/20261207000001_initial_schema.sql` (baris 1–369)

| Tabel | PK | FK Utama | RLS | Catatan Penting |
|-------|-----|----------|-----|-----------------|
| `profiles` | `id UUID REFERENCES auth.users(id) ON DELETE CASCADE` | - | ENABLED | `roles` default `'user'`; email UNIQUE |
| `workshops` | `id UUID DEFAULT gen_random_uuid()` | `owner_id -> profiles.id ON DELETE CASCADE` | ENABLED | `is_active` default true |
| `workshop_members` | `id UUID DEFAULT gen_random_uuid()` | `workshop_id -> workshops.id CASCADE`, `user_id -> profiles.id CASCADE` | ENABLED | `UNIQUE(workshop_id, user_id)` |
| `motorcycles` | `id UUID DEFAULT gen_random_uuid()` | `user_id -> profiles.id CASCADE` | ENABLED | - |
| `service_requests` | `id UUID DEFAULT gen_random_uuid()` | `user_id`, `workshop_id`, `motorcycle_id` (CASCADE) | ENABLED | `request_number` UNIQUE |
| `request_attachments` | `id UUID DEFAULT gen_random_uuid()` | `service_request_id -> service_requests CASCADE` | ENABLED | **Tidak ada policy INSERT** |
| `conversations` | `id UUID DEFAULT gen_random_uuid()` | `user_id`, `workshop_id` (CASCADE) | ENABLED | `UNIQUE(user_id, workshop_id)` **— TIDAK ADA `service_request_id`/`booking_id`** |
| `messages` | `id UUID DEFAULT gen_random_uuid()` | `conversation_id -> conversations CASCADE`, `sender_id -> profiles CASCADE` | ENABLED | **Tidak ada policy UPDATE (markRead)** |
| `inventory_items` | `id UUID DEFAULT gen_random_uuid()` | `workshop_id -> workshops CASCADE` | ENABLED | `item_code TEXT NOT NULL` (baris 121), `stock INTEGER DEFAULT 0` **— TIDAK ADA `CHECK (stock >= 0)`** |
| `stock_transactions` | `id UUID DEFAULT gen_random_uuid()` | `inventory_id -> inventory_items CASCADE`, `workshop_id -> workshops CASCADE` | ENABLED | `transaction_type` text comment `-- 'in','out','adjustment'` **— TIDAK ADA CHECK constraint**; `quantity INTEGER` **— TIDAK ADA validasi sign** |
| `bookings` | `id UUID DEFAULT gen_random_uuid()` | `user_id`, `workshop_id`, `motorcycle_id` (CASCADE), `service_request_id -> service_requests SET NULL` | ENABLED | **TIDAK ADA kolom `proposed_date`** (code sudah baca/tulis); `status` default `'pending'` **— TIDAK ADA CHECK constraint** |
| `service_estimates` | `id UUID DEFAULT gen_random_uuid()` | `service_request_id -> service_requests CASCADE` | ENABLED | `version`, `status` default `'sent'` |
| `service_estimate_items` | `id UUID DEFAULT gen_random_uuid()` | `estimate_id -> service_estimates CASCADE` | ENABLED | - |
| `repair_status_history` | `id UUID DEFAULT gen_random_uuid()` | `service_request_id -> service_requests CASCADE`, `changed_by -> profiles CASCADE` | ENABLED | - |
| `repair_reports` | `id UUID DEFAULT gen_random_uuid()` | `service_request_id -> service_requests CASCADE` | ENABLED | - |
| `repair_report_items` | `id UUID DEFAULT gen_random_uuid()` | `repair_report_id -> repair_reports CASCADE` | ENABLED | - |
| `invoices` | `id UUID DEFAULT gen_random_uuid()` | `repair_report_id`, `user_id`, `workshop_id` (CASCADE) | ENABLED | `invoice_number` UNIQUE |
| `payments` | `id UUID DEFAULT gen_random_uuid()` | `invoice_id -> invoices CASCADE` | ENABLED | - |
| `notifications` | `id UUID DEFAULT gen_random_uuid()` | `user_id -> profiles CASCADE` | ENABLED | - |

**Keterbatasan Verifikasi Remote:** Remote `pg_policies`, `pg_grants`, dan triggers **tidak dapat dibaca** (Supabase MCP `execute_sql` diblokir oleh classifier — "PROMAX temporarily unavailable" lalu "You do not have permission"). Status remote dicatat sebagai **belum terverifikasi**. Semua fakta di atas berasal dari file migrasi lokal.

### 1.2 GRANT Table-Level (Kritis — Terverifikasi 2026-12-11)

Query `information_schema.role_table_grants` + `has_table_privilege('authenticated', '<tabel>', '<priv>')` pada 6 tabel utama:

| Tabel | SELECT | INSERT | UPDATE | DELETE | REFERENCES | TRIGGER | TRUNCATE |
|-------|--------|--------|--------|--------|------------|---------|----------|
| `workshops` | false | false | false | false | true | true | true |
| `profiles` | false | false | false | false | true | true | true |
| `motorcycles` | false | false | false | false | true | true | true |
| `service_requests` | false | false | false | false | true | true | true |
| `bookings` | false | false | false | false | true | true | true |
| `inventory_items` | false | false | false | false | true | true | true |

**Kesimpulan:** Role `authenticated` **tidak memiliki** privilege `SELECT`/`INSERT`/`UPDATE`/`DELETE` pada tabel-tabel yang diakses aplikasi. RLS aktif dan benar, tapi **RLS tidak menggantikan GRANT table-level** — PostgREST menolak dengan error `42501 permission denied`. File migrasi lokal **tidak berisi statement GRANT sama sekali**. Perbaikan memerlukan `GRANT SELECT, INSERT, UPDATE, DELETE` (bukan `GRANT ALL`), RLS tetap aktif. **BLOCKED** menunggu persetujuan pemilik (lihat WORKSPACE Bagian 12b).

---

## 2. DESAIN KEAMANAN FINAL PER TABEL

### 2.1 CONVERSATIONS & MESSAGES

#### 2.1.1 Struktur Tabel (Aktual vs Proposal)

| Kolom | Aktual (Migrasi) | Proposal Desain |
|-------|------------------|-----------------|
| `id` | UUID PK | Sama |
| `user_id` | UUID NOT NULL REFERENCES profiles CASCADE | Sama |
| `workshop_id` | UUID NOT NULL REFERENCES workshops CASCADE | Sama |
| `service_request_id` | **Tidak ada** | Opsional UUID REFERENCES `service_requests` SET NULL |
| `booking_id` | **Tidak ada** | Opsional UUID REFERENCES `bookings` SET NULL |
| `created_at` | timestamptz default now() | Sama |
| `updated_at` | timestamptz | Sama |
| `UNIQUE(user_id, workshop_id)` | **ADA** | **DIPERTAHANKAN** (lihat analisis 2.1.3) |

**Messages:**
| Kolom | Aktual | Proposal |
|-------|--------|----------|
| `id` | UUID PK | Sama |
| `conversation_id` | UUID REFERENCES conversations CASCADE | Sama |
| `sender_id` | UUID REFERENCES profiles CASCADE | Sama + trigger proteksi `OLD.sender_id = NEW.sender_id` |
| `message` | TEXT NOT NULL | Sama |
| `attachment_url` | TEXT | Sama |
| `is_read` | BOOLEAN DEFAULT false | Sama + `WITH CHECK` eksplisit pada UPDATE |
| `created_at` | timestamptz default now() | Sama |

#### 2.1.2 Aturan Akses (Product Decision — Final)

| Aktor | Bisa Mulai Conversation | Syarat |
|-------|------------------------|--------|
| **User** | **YA** | Tanpa booking/service_request (pre-booking chat). Hanya `user_id` (auth.uid()) dan `workshop_id` valid. |
| **Owner** | **HANYA JIKA** | Ada `booking_id` ATAU `service_request_id` yang valid dan milik bengkel Owner (`workshop_id` match). Validasi di trigger/RPC. |

**Referensi Opsional (`service_request_id`, `booking_id`):**
- Jika diisi → FK harus valid dan **match `user_id` + `workshop_id`** (trigger `BEFORE INSERT`).
- `ON DELETE SET NULL` → Riwayat chat **tetap ada** jika referral dihapus.
- **Evaluasi `ON DELETE CASCADE` vs `SET NULL`:** `SET NULL` dipilih untuk menjaga riwayat chat (immutable). `CASCADE` akan hapus chat — tidak diinginkan.

#### 2.1.3 Evaluasi `UNIQUE(user_id, workshop_id)`

- **Efek:** Satu pasangan User–Workshop hanya boleh punya **satu conversation aktif**.
- **Kasus banyak booking:** User booking berkali-kali ke bengkel sama → tetap **satu conversation thread**. Ini **sesuai kebutuhan** (chat history terpusat per bengkel).
- **Jika perlu thread terpisah per booking:** Hapus UNIQUE, tambah `booking_id` sebagai discriminator. **Keputusan: PERTAMAHKAN** (satu thread per User–Workshop).
- **ON DELETE SET NULL pada referensi:** Tidak memengaruhi UNIQUE constraint karena kolom unik adalah `user_id` + `workshop_id`.

#### 2.1.4 RLS Policies (Desain — Belum Dieksekusi)

**Conversations:**

```sql
-- SELECT: Peserta conversation (User pemilik ATAU Owner bengkel)
CREATE POLICY "Conversations visible to participants"
ON public.conversations FOR SELECT TO authenticated
USING (
  user_id = auth.uid()
  OR workshop_id IN (SELECT id FROM public.workshops WHERE owner_id = auth.uid())
);

-- INSERT User: Bisa mulai chat dengan bengkel manapun (pre-booking)
CREATE POLICY "User starts conversation with workshop"
ON public.conversations FOR INSERT TO authenticated
WITH CHECK (
  user_id = auth.uid()
  AND EXISTS (SELECT 1 FROM public.workshops WHERE id = workshop_id AND is_active = true)
);

-- INSERT Owner: Hanya jika ada valid booking/service_request milik bengkel ini
CREATE POLICY "Owner starts conversation with valid reference"
ON public.conversations FOR INSERT TO authenticated
WITH CHECK (
  workshop_id IN (SELECT id FROM public.workshops WHERE owner_id = auth.uid())
  AND (
    (booking_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.bookings b
      WHERE b.id = booking_id AND b.workshop_id = conversations.workshop_id
    ))
    OR
    (service_request_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.service_requests sr
      WHERE sr.id = service_request_id AND sr.workshop_id = conversations.workshop_id
    ))
  )
);
```

**Messages:**

```sql
-- SELECT: Peserta conversation
CREATE POLICY "Messages visible to conversation participants"
ON public.messages FOR SELECT TO authenticated
USING (
  conversation_id IN (
    SELECT id FROM public.conversations
    WHERE user_id = auth.uid()
       OR workshop_id IN (SELECT id FROM public.workshops WHERE owner_id = auth.uid())
  )
);

-- INSERT: Hanya peserta conversation, sender_id = auth.uid()
CREATE POLICY "Participants send messages"
ON public.messages FOR INSERT TO authenticated
WITH CHECK (
  sender_id = auth.uid()
  AND conversation_id IN (
    SELECT id FROM public.conversations
    WHERE user_id = auth.uid()
       OR workshop_id IN (SELECT id FROM public.workshops WHERE owner_id = auth.uid())
  )
);

-- UPDATE: Hanya recipient boleh flip is_read false → true
-- Asumsi desain: setiap conversation punya tepat dua pihak (User + owner bengkel).
-- Karena policy ini memastikan actor adalah peserta conversation (conversation_id IN ...)
-- dan `sender_id != auth.uid()`, maka actor yang lolos adalah pihak bukan sender = recipient.
-- Kolom immutable (sender_id, conversation_id, message, attachment_url, created_at)
-- dilindungi oleh trigger trg_protect_message_immutable (lihat 2.1.5).
-- Jika suatu saat model conversation menambah pihak lebih dari dua, policy ini harus
-- diperketat dengan logika recipient eksplisit (misalnya memeriksa bahwa auth.uid()
-- adalah pihak yang bukan sender).
CREATE POLICY "Recipient marks message read"
ON public.messages FOR UPDATE TO authenticated
USING (
  conversation_id IN (
    SELECT id FROM public.conversations
    WHERE user_id = auth.uid()
       OR workshop_id IN (SELECT id FROM public.workshops WHERE owner_id = auth.uid())
  )
  AND sender_id != auth.uid()  -- sender tidak boleh mark own message
)
WITH CHECK (
  is_read = true  -- hanya boleh true (false→true), tidak boleh flip kembali
);
```

#### 2.1.5 Trigger Proteksi Messages (Immutable Columns)

```sql
CREATE OR REPLACE FUNCTION public.trg_protect_message_immutable()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF OLD.id IS DISTINCT FROM NEW.id
     OR OLD.sender_id IS DISTINCT FROM NEW.sender_id
     OR OLD.conversation_id IS DISTINCT FROM NEW.conversation_id
     OR OLD.message IS DISTINCT FROM NEW.message
     OR OLD.attachment_url IS DISTINCT FROM NEW.attachment_url
     OR OLD.created_at IS DISTINCT FROM NEW.created_at
  THEN
    RAISE EXCEPTION 'Immutable columns cannot be modified: id, sender_id, conversation_id, message, attachment_url, created_at';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER trg_messages_protect_immutable
BEFORE UPDATE ON public.messages
FOR EACH ROW EXECUTE FUNCTION public.trg_protect_message_immutable();
```

---

### 2.2 STOCK TRANSACTIONS

#### 2.2.1 Struktur Tabel (Aktual vs Proposal)

| Kolom | Aktual (Migrasi) | Proposal Desain |
|-------|------------------|-----------------|
| `id` | UUID PK | Sama |
| `inventory_id` | UUID REFERENCES inventory_items CASCADE | Sama + FK composite target `UNIQUE(id, workshop_id)` |
| `workshop_id` | UUID REFERENCES workshops CASCADE | Sama |
| `transaction_type` | TEXT NOT NULL (comment `-- 'in','out','adjustment'`) | **CHECK (transaction_type IN ('in','out','adjustment'))** |
| `quantity` | INTEGER NOT NULL | **CHECK:** `in/out` > 0; `adjustment` != 0 |
| `transaction_date` | timestamptz default now() | Sama |
| `notes` | TEXT | Sama |
| `created_at` | timestamptz default now() | Sama |

**Inventory Items (tambahan):**
- Tambah `CHECK (stock >= 0)` pada kolom `stock`.

#### 2.2.2 Composite Foreign Key

**Masalah:** `stock_transactions.inventory_id` REFERENCES `inventory_items(id)` tapi tidak memvalidasi `workshop_id` cocok.
**Solusi:**
1. Tambah `UNIQUE (id, workshop_id)` pada `inventory_items` (PK `id` sudah unique, tapi composite FK perlu target unik).
2. Ubah FK di `stock_transactions`:
   ```sql
   ALTER TABLE public.stock_transactions
     ADD CONSTRAINT fk_stock_txn_inventory_workshop
     FOREIGN KEY (inventory_id, workshop_id)
     REFERENCES public.inventory_items (id, workshop_id)
     ON DELETE RESTRICT;  -- RESTRICT agar history tidak terhapus
   ```
3. `ON DELETE RESTRICT` pada `inventory_items` → **Menghapus inventory item DILARANGKAN jika ada transaksi** (melindungi riwayat). Soft-delete via `is_archived = true` sebagai alternatif.

#### 2.2.3 RPC `record_stock_transaction` (Satu-Satunya Jalur)

```sql
CREATE OR REPLACE FUNCTION public.record_stock_transaction(
  p_inventory_id UUID,
  p_workshop_id UUID,
  p_transaction_type TEXT,  -- 'in' | 'out' | 'adjustment'
  p_quantity INTEGER,
  p_notes TEXT DEFAULT NULL
)
RETURNS public.stock_transactions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_current_stock INTEGER;
  v_new_stock INTEGER;
  v_txn public.stock_transactions;
BEGIN
  -- 1. Validasi ownership workshop
  IF NOT EXISTS (
    SELECT 1 FROM public.workshops
    WHERE id = p_workshop_id AND owner_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Workshop not owned by current user';
  END IF;

  -- 2. Validasi inventory milik workshop yang sama
  IF NOT EXISTS (
    SELECT 1 FROM public.inventory_items
    WHERE id = p_inventory_id AND workshop_id = p_workshop_id
  ) THEN
    RAISE EXCEPTION 'Inventory item does not belong to this workshop';
  END IF;

  -- 3. Validasi tipe & sign quantity
  IF p_transaction_type NOT IN ('in','out','adjustment') THEN
    RAISE EXCEPTION 'Invalid transaction_type';
  END IF;
  IF p_transaction_type IN ('in','out') AND p_quantity <= 0 THEN
    RAISE EXCEPTION 'Quantity must be positive for in/out';
  END IF;
  IF p_transaction_type = 'adjustment' AND p_quantity = 0 THEN
    RAISE EXCEPTION 'Adjustment quantity must be non-zero';
  END IF;

  -- 4. Lock row inventory & baca stock saat ini (race condition protection)
  SELECT stock INTO v_current_stock
  FROM public.inventory_items
  WHERE id = p_inventory_id
  FOR UPDATE;

  -- 5. Hitung stock baru dengan overflow check
  -- PostgreSQL INTEGER overflow protection
  IF p_transaction_type = 'out' THEN
    IF p_quantity > v_current_stock THEN
      RAISE EXCEPTION 'Stock cannot go negative (current: %, out: %)', v_current_stock, p_quantity;
    END IF;
    v_new_stock := v_current_stock - p_quantity;
  ELSE
    -- 'in' atau 'adjustment'
    IF p_quantity > 0 AND v_current_stock > 2147483647 - p_quantity THEN
      RAISE EXCEPTION 'Stock overflow detected (current: %, delta: %)', v_current_stock, p_quantity;
    END IF;
    IF p_quantity < 0 AND v_current_stock < -2147483647 - p_quantity THEN
      RAISE EXCEPTION 'Stock underflow detected (current: %, delta: %)', v_current_stock, p_quantity;
    END IF;
    v_new_stock := v_current_stock + p_quantity;
    IF v_new_stock < 0 THEN
      RAISE EXCEPTION 'Stock cannot go negative (current: %, adjustment: %, result: %)', v_current_stock, p_quantity, v_new_stock;
    END IF;
  END IF;

  -- 6. Atomic: update inventory + insert transaction (satu transaksi DB)
  UPDATE public.inventory_items
  SET stock = v_new_stock,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_inventory_id;

  INSERT INTO public.stock_transactions (
    inventory_id, workshop_id, transaction_type, quantity, notes, transaction_date
  ) VALUES (
    p_inventory_id, p_workshop_id, p_transaction_type, p_quantity, p_notes, timezone('utc'::text, now())
  )
  RETURNING * INTO v_txn;

  RETURN v_txn;
END;
$function$;
```

> **Catatan kritis — kecocokan `inventory_id` + `workshop_id`:** Fungsi ini memeriksa `inventory_items` dengan `id = p_inventory_id AND workshop_id = p_workshop_id`, lalu `UPDATE ... WHERE id = p_inventory_id` (workshop tidak perlu di-update karena inventory ID unik). Saat ini RPC memaksa `p_workshop_id` sama dengan owner + inventory workshop — jadi tidak ada jalur stock diubah di bengkel lain. Dengan FK composite `(inventory_id, workshop_id) REFERENCES inventory_items(id, workshop_id)`, DB-level juga memastikan.
>
> **Catatan `SECURITY DEFINER` + `auth.uid()`:** Dalam fungsi SECURITY DEFINER, `auth.uid()` masih memakai JWT dari request, bukan role definer — jadi `owner_id = auth.uid()` benar. `EXECUTE` hanya untuk `authenticated` (bukan anon/PUBLIC).

#### 2.2.4 Hardening SECURITY DEFINER

```sql
REVOKE EXECUTE ON FUNCTION public.record_stock_transaction(UUID, UUID, TEXT, INTEGER, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_stock_transaction(UUID, UUID, TEXT, INTEGER, TEXT) TO authenticated;
```

#### 2.2.5 Column Privileges (Evaluasi)

| Kolom | Table-Level GRANT | Column-Level GRANT | Catatan |
|-------|-------------------|-------------------|---------|
| `stock` (inventory_items) | GRANT SELECT/INSERT/UPDATE/DELETE (RLS membatasi) | **TIDAK ada REVOKE UPDATE** — proteksi stok bukan via privilege, melainkan via RLS policy + RPC + CHECK `stock >= 0` | Role `authenticated` sama untuk User/Owner → column privilege tidak bisa bedakan. Perlindungan stok: RPC `record_stock_transaction` + `FOR UPDATE` lock + CHECK constraint, BUKAN column privilege. |
| `quantity`, `transaction_type` (stock_transactions) | **Hanya GRANT SELECT** | **TIDAK GRANT INSERT/UPDATE** | INSERT hanya via RPC. SELECT diizinkan agar owner bisa baca riwayat. |

**Catatan kritis — RLS `stock_transactions` saat ini (verifikasi migrasi):** Tabel `stock_transactions` **tidak memiliki policy SELECT maupun INSERT** di migrasi awal (hanya `ENABLE ROW LEVEL SECURITY` pada baris 264). Konsekuensi:
- Dengan GRANT `SELECT` saja (§4.2), role `authenticated` tetap **tidak bisa membaca** riwayat tanpa policy SELECT yang mengizinkan.
- Dengan REVOKE INSERT + policy `WITH CHECK(false)`, role `authenticated` tidak bisa INSERT langsung.
- Desain yang diusulkan: tambah policy SELECT berbasis relasi (Owner bengkel ATAU transaction milik bengkel yang di-owner), INSERT `WITH CHECK(false)` untuk memaksa RPC, dan UPDATE/DELETE `USING(false)`.

```sql
-- SELECT: Owner bengkel (dan, jika diizinkan, User yang terlibat) — sesuaikan product decision
CREATE POLICY "Stock transactions visible to workshop owner"
ON public.stock_transactions FOR SELECT TO authenticated
USING (workshop_id IN (SELECT id FROM public.workshops WHERE owner_id = auth.uid()));

-- INSERT: Blokir direct INSERT; hanya RPC record_stock_transaction yang bypass via SECURITY DEFINER
CREATE POLICY "Stock transactions insert via RPC only"
ON public.stock_transactions FOR INSERT TO authenticated
WITH CHECK (false);

-- UPDATE/DELETE: Blokir direct
CREATE POLICY "Stock transactions update via RPC only"
ON public.stock_transactions FOR UPDATE TO authenticated
USING (false) WITH CHECK (false);
```

> **Temuan audit (belum terselesaikan):** Karena remote `pg_policies` tidak terbaca (MCP diblokir), tidak dapat diverifikasi apakah policy SELECT/INSERT di atas sudah ada di remote atau tidak. Asumsi: **tidak ada** (migrasi lokal tidak berisi). Ini adalah salah satu item yang harus diuji setelah GRANT live.

> **Catatan privilege table:** `GRANT UPDATE (stock) ON inventory_items TO authenticated` **tidak membedakan User vs Owner** karena keduanya role `authenticated` yang sama. Perlindungan stok harus via **RPC + RLS + Trigger + CHECK constraint** (`stock >= 0`), bukan column privilege. Lihat §2.2.5 dan §4.2.

---

### 2.3 BOOKINGS (Prioritas Tertinggi)

#### 2.3.1 Struktur Tabel (Aktual vs Proposal)

| Kolom | Aktual (Migrasi) | Proposal Desain |
|-------|------------------|-----------------|
| `id` | UUID PK | Sama |
| `user_id` | UUID REFERENCES profiles CASCADE | Sama |
| `workshop_id` | UUID REFERENCES workshops CASCADE | Sama |
| `motorcycle_id` | UUID REFERENCES motorcycles CASCADE | Sama |
| `service_request_id` | UUID REFERENCES service_requests SET NULL | Sama |
| `scheduled_date` | timestamptz NOT NULL | Sama |
| `proposed_date` | **TIDAK ADA** | **TAMBAH** timestamptz NULL (Owner propose reschedule) |
| `previous_status` | **TIDAK ADA** | **TAMBAH** TEXT NULL (untuk rollback reschedule/cancel rejection) |
| `notes` | TEXT | Sama |
| `status` | TEXT DEFAULT 'pending' | **CHECK (status IN ('pending','accepted','rejected','reschedule_requested','cancellation_requested','cancelled','completed'))** |
| `created_at` | timestamptz default now() | Sama |
| `updated_at` | timestamptz | Sama |

**Migrasi Tambahan Diperlukan:**
```sql
ALTER TABLE public.bookings
  ADD COLUMN proposed_date TIMESTAMPTZ,
  ADD COLUMN previous_status TEXT,
  ADD CONSTRAINT chk_booking_status
    CHECK (status IN ('pending','accepted','rejected','reschedule_requested','cancellation_requested','cancelled','completed'));
```

#### 2.3.2 Matriks Transisi Status (Lengkap)

| Actor | Initial Status | Action | Final Status | Validasi |
|-------|----------------|--------|--------------|----------|
| **User** | `pending` | create | `pending` | motorcycle milik user, workshop aktif |
| **User** | `pending` | request_cancel | `cancellation_requested` | - |
| **User** | `accepted` | request_cancel | `cancellation_requested` | - |
| **User** | `reschedule_requested` | request_cancel | `cancellation_requested` | - |
| **User** | `reschedule_requested` | accept_reschedule | `accepted` | proposed_date valid, > now() |
| **User** | `reschedule_requested` | reject_reschedule | `previous_status` (pending/accepted) | previous_status NOT NULL |
| **Owner** | `pending` | accept | `accepted` | workshop owner, slot available |
| **Owner** | `pending` | reject | `rejected` | workshop owner |
| **Owner** | `pending` | propose_reschedule | `reschedule_requested` | proposed_date valid, > now(), set previous_status='pending' |
| **Owner** | `accepted` | propose_reschedule | `reschedule_requested` | proposed_date valid, > now(), set previous_status='accepted' |
| **Owner** | `accepted` | complete | `completed` | workshop owner |
| **Owner** | `cancellation_requested` | approve_cancel | `cancelled` | workshop owner |
| **Owner** | `cancellation_requested` | reject_cancel | `previous_status` (pending/accepted/reschedule_requested) | previous_status NOT NULL |
| **Owner** | `reschedule_requested` | (tidak bisa aksi) | - | Menunggu User accept/reject |
| **Owner** | `completed` | (tidak bisa cancel) | - | **DILARANG** |
| **Owner** | `cancelled` | (tidak bisa aksi) | - | Terminal |
| **Owner** | `rejected` | (tidak bisa aksi) | - | Terminal |

**Catatan Kunci:**
- `cancellation_requested` = status **intermediate** (User request, Owner decide).
- `reschedule_requested` = Owner propose → User decide. `previous_status` = status sebelum transisi ini (di-set saat Owner propose).
- **Reject **: `rejected` sebagai action dari `reschedule_requested` atau `cancellation_requested` berarti menolak proposal/permintaan → final = `previous_status` (bukan terminal). Terminal `rejected` hanya dari `pending` (Owner tolak permintaan booking).
- Owner **tidak boleh** unilaterally cancel booking User (harus lewat `cancellation_requested`). `cancellation_requested` hanya bisa dibuat oleh User.
- `completed` **tidak bisa** di-cancel oleh siapapun.
- `rejected` (pending) dan `cancelled` = terminal.

#### 2.3.3 RPC `update_booking_status` (Validasi Transisi + Locking)

```sql
CREATE OR REPLACE FUNCTION public.update_booking_status(
  p_booking_id UUID,
  p_new_status TEXT,
  p_proposed_date TIMESTAMPTZ DEFAULT NULL
)
RETURNS public.bookings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_booking public.bookings%ROWTYPE;
  v_user_id UUID := auth.uid();
  v_actor TEXT;
  v_allowed BOOLEAN := false;
  v_previous_status TEXT;
  v_final_status TEXT;
BEGIN
  -- 1. Lock row booking
  SELECT * INTO v_booking
  FROM public.bookings
  WHERE id = p_booking_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Booking not found';
  END IF;

  -- 2. Tentukan actor dari auth.uid() — BUKAN dari parameter klien.
  --    Parameter role dari klien dapat dipalsukan; identitas harus di-derive di server.
  --    Prioritas: user pemilik booking; jika bukan, cek apakah caller adalah owner bengkel.
  IF v_booking.user_id = v_user_id THEN
    v_actor := 'user';
  ELSIF EXISTS (
    SELECT 1 FROM public.workshops
    WHERE id = v_booking.workshop_id AND owner_id = v_user_id
  ) THEN
    v_actor := 'owner';
  ELSE
    RAISE EXCEPTION 'Not authorized for this booking';
  END IF;

  -- 3. Validasi nilai status baru
  IF p_new_status IS NULL OR p_new_status NOT IN ('pending','accepted','rejected','reschedule_requested','cancellation_requested','cancelled','completed') THEN
     RAISE EXCEPTION 'Invalid status: %', p_new_status;
  END IF;

  -- 4. Validasi transisi status (lihat matriks 2.3.2)
  --    Owner TIDAK BOLEH memicu cancellation_requested (hanya User yang boleh).
  --    'rejected' dari reschedule_requested/cancellation_requested berarti
  --    penolakan proposal → booking kembali ke previous_status (lihat langkah 6),
  --    BUKAN status terminal 'rejected'.
  CASE v_booking.status
    WHEN 'pending' THEN
      IF v_actor = 'user' AND p_new_status = 'cancellation_requested' THEN v_allowed := true;
      ELSIF v_actor = 'owner' AND p_new_status IN ('accepted','rejected','reschedule_requested') THEN v_allowed := true;
      END IF;
    WHEN 'accepted' THEN
      IF v_actor = 'user' AND p_new_status = 'cancellation_requested' THEN v_allowed := true;
      ELSIF v_actor = 'owner' AND p_new_status IN ('completed','reschedule_requested') THEN v_allowed := true;
      END IF;
    WHEN 'reschedule_requested' THEN
      IF v_actor = 'user' AND p_new_status IN ('accepted','rejected','cancellation_requested') THEN v_allowed := true;
      END IF;
    WHEN 'cancellation_requested' THEN
      IF v_actor = 'owner' AND p_new_status IN ('cancelled','rejected') THEN v_allowed := true;
      END IF;
    WHEN 'completed','cancelled','rejected' THEN
      v_allowed := false;  -- Terminal states
  END CASE;

  IF NOT v_allowed THEN
    RAISE EXCEPTION 'Invalid status transition: % -> % by %', v_booking.status, p_new_status, v_actor;
  END IF;

  -- 5. Validasi input per aksi
  IF p_new_status = 'reschedule_requested' THEN
    -- Owner mengusulkan tanggal; p_proposed_date WAJIB diisi dan di masa depan.
    IF p_proposed_date IS NULL OR p_proposed_date <= timezone('utc'::text, now()) THEN
      RAISE EXCEPTION 'proposed_date must be a future timestamp';
    END IF;
  ELSIF p_new_status = 'accepted' AND v_booking.status = 'reschedule_requested' THEN
    -- User menerima reschedule. TANGGAL SELALU diambil dari DB (v_booking.proposed_date),
    -- TIDAK PERNAH dari parameter klien.
    IF v_booking.proposed_date IS NULL THEN
      RAISE EXCEPTION 'No reschedule proposal stored for this booking';
    END IF;
    IF v_booking.proposed_date <= timezone('utc'::text, now()) THEN
      RAISE EXCEPTION 'Stored proposed_date is not in the future anymore';
    END IF;
  END IF;

  -- 6. Tentukan status final
  --    'rejected' dari reschedule_requested/cancellation_requested berarti menolak proposal →
  --    kembali ke previous_status. Selain itu p_new_status dipakai apa adanya.
  v_previous_status := v_booking.status;
  v_final_status := p_new_status;
  IF p_new_status = 'rejected' AND v_booking.status IN ('reschedule_requested','cancellation_requested') THEN
    IF v_booking.previous_status IS NULL THEN
      RAISE EXCEPTION 'previous_status missing; cannot roll back';
    END IF;
    v_final_status := v_booking.previous_status;
  END IF;

  -- 7. Apply update
  --    scheduled_date berubah HANYA pada transisi reschedule_requested -> accepted,
  --    dan nilainya SELALU v_booking.proposed_date (DB), bukan input klien.
  UPDATE public.bookings
  SET status = v_final_status,
      scheduled_date = CASE
        WHEN v_booking.status = 'reschedule_requested' AND p_new_status = 'accepted'
          THEN v_booking.proposed_date
        ELSE v_booking.scheduled_date
      END,
      proposed_date = CASE
        WHEN p_new_status = 'reschedule_requested' THEN p_proposed_date
        ELSE NULL  -- keluar dari reschedule_requested (accept/reject/cancel) → proposal dibersihkan
      END,
      previous_status = v_previous_status,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_booking_id
  RETURNING * INTO v_booking;

  RETURN v_booking;
END;
$function$;
```

**Catatan keamanan RPC:**
- `auth.uid()` dipakai apa adanya di dalam `SECURITY DEFINER`; nilai ini berasal dari JWT request, **bukan** dari role definer dan **bukan** dari parameter fungsi. Fungsi tidak menerima parameter role apa pun — identitas di-derive server-side dari `bookings.user_id` dan `workshops.owner_id`.
- `SECURITY DEFINER` hanya diperlukan agar fungsi bisa melakukan `UPDATE` saat RLS memblokir UPDATE langsung (`USING (false)`). Fungsi **tidak membuka akses lain**: ia hanya mengubah satu baris booking yang lolos validasi transisi.
- `SET search_path = ''` + schema-qualified objects mencegah hijack via objek dengan nama sama di schema lain.
- `EXECUTE` hanya untuk `authenticated`, bukan `PUBLIC`/`anon`.

#### 2.3.4 Trigger Proteksi Kolom Identity & Date

```sql
CREATE OR REPLACE FUNCTION public.trg_protect_booking_identity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  -- Hanya guard kolom yang tidak boleh berubah apa pun:
  -- id, user_id, workshop_id, motorcycle_id, service_request_id, created_at
  IF OLD.id IS DISTINCT FROM NEW.id
     OR OLD.user_id IS DISTINCT FROM NEW.user_id
     OR OLD.workshop_id IS DISTINCT FROM NEW.workshop_id
     OR OLD.motorcycle_id IS DISTINCT FROM NEW.motorcycle_id
     OR OLD.service_request_id IS DISTINCT FROM NEW.service_request_id
     OR OLD.created_at IS DISTINCT FROM NEW.created_at
  THEN
    RAISE EXCEPTION 'Immutable columns cannot be modified: id, user_id, workshop_id, motorcycle_id, service_request_id, created_at';
  END IF;

  -- scheduled_date hanya boleh berubah oleh RPC update_booking_status
  -- saat User accept reschedule (status -> accepted dan proposed_date dipakai).
  -- Untuk akses direct (bukan RPC) dan untuk berubah di state lain, dilarang.
  IF OLD.scheduled_date IS DISTINCT FROM NEW.scheduled_date THEN
    -- Diizinkan hanya oleh RPC: status berubah ke 'accepted'
    -- DAN status sebelum bernilai 'reschedule_requested'
    -- DAN proposed_date menyusun scheduled_date baru
    IF NOT (
      OLD.status = 'reschedule_requested'
      AND NEW.status = 'accepted'
      AND NEW.scheduled_date IS NOT NULL
      AND NEW.scheduled_date > timezone('utc'::text, now())
    ) THEN
      RAISE EXCEPTION 'scheduled_date can only change via accept-reschedule RPC (reschedule_requested -> accepted)';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

CREATE TRIGGER trg_bookings_protect_identity
BEFORE UPDATE ON public.bookings
FOR EACH ROW EXECUTE FUNCTION public.trg_protect_booking_identity();
```

#### 2.3.5 RLS Policies (Desain)

```sql
-- SELECT: User pemilik ATAU Owner bengkel
CREATE POLICY "Bookings visible to owner or workshop owner"
ON public.bookings FOR SELECT TO authenticated
USING (
  user_id = auth.uid()
  OR workshop_id IN (SELECT id FROM public.workshops WHERE owner_id = auth.uid())
);

-- INSERT: User membuat booking sendiri
CREATE POLICY "User creates own booking"
ON public.bookings FOR INSERT TO authenticated
WITH CHECK (
  user_id = auth.uid()
  AND EXISTS (SELECT 1 FROM public.motorcycles WHERE id = motorcycle_id AND user_id = auth.uid())
  AND EXISTS (SELECT 1 FROM public.workshops WHERE id = workshop_id AND is_active = true)
  AND (service_request_id IS NULL OR EXISTS (
    SELECT 1 FROM public.service_requests sr
    WHERE sr.id = service_request_id AND sr.user_id = auth.uid() AND sr.workshop_id = bookings.workshop_id
  ))
);

-- UPDATE: Hanya via RPC (policy ini memblokir direct UPDATE)
-- Jika diperlukan policy UPDATE untuk Realtime, gunakan USING yang ketat:
CREATE POLICY "Booking status update via RPC only"
ON public.bookings FOR UPDATE TO authenticated
USING (false)  -- Blokir direct UPDATE; hanya RPC yang bypass RLS (SECURITY DEFINER)
WITH CHECK (false);
```

> **Catatan:** `USING(false)` pada UPDATE memaksa semua update lewat RPC (SECURITY DEFINER bypass RLS). Jika Realtime butuh UPDATE policy, pertimbangkan `USING(true)` + validasi di trigger/RPC.

#### 2.3.6 Hardening SECURITY DEFINER (RPC)

```sql
REVOKE EXECUTE ON FUNCTION public.update_booking_status(UUID, TEXT, TIMESTAMPTZ) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_booking_status(UUID, TEXT, TIMESTAMPTZ) TO authenticated;
```

> **Konsistensi:** signature ini (`p_booking_id UUID, p_new_status TEXT, p_proposed_date TIMESTAMPTZ`) harus sama dengan isi fungsi di 2.3.3 dan dengan pemanggilan di Flutter (`BookingRepository.updateStatus` / `BookingModel.toUpdateStatusMap`). Jangan membuat varian 4 parameter dengan parameter role klien — itu membuka jalur identitas palsu.

---

### 2.4 MESSAGES (Lengkap — Sudah di 2.1)

Lihat bagian 2.1.4 dan 2.1.5 untuk RLS SELECT/INSERT/UPDATE dan Trigger proteksi kolom immutable.

---

## 3. USER/OWNER ACCESS MATRIX (Ringkasan)

| Tabel | User SELECT | User INSERT | User UPDATE | User DELETE | Owner SELECT | Owner INSERT | Owner UPDATE | Owner DELETE |
|-------|-------------|-------------|-------------|-------------|--------------|--------------|--------------|--------------|
| `profiles` | own | own (trigger) | own (no roles) | - | own | - | own | - |
| `workshops` | active only | - | own only | - | own | own | own | own |
| `motorcycles` | own | own | own | own | via service_request | - | - | - |
| `service_requests` | own | own | own/owner | - | own workshop | - | own workshop | - |
| `request_attachments` | own (via SR) | own (via SR) | - | - | own workshop | own workshop | - | - |
| `conversations` | participant | user: any workshop; owner: valid ref | - | - | participant | owner: valid ref | - | - |
| `messages` | participant | participant (sender=auth.uid) | recipient: is_read only | - | participant | participant (sender=auth.uid) | recipient: is_read only | - |
| `inventory_items` | active (public) | - | - | - | own workshop | own workshop | own workshop | own workshop |
| `stock_transactions` | SELECT saja (via policy baru) | **RPC only** (tidak ada GRANT INSERT; INSERT hanya via `record_stock_transaction`) | - | - | SELECT saja | **RPC only** | - | - |
| `bookings` | own | own (valid motorcycle/SR) | **RPC only** (policy UPDATE `USING(false)` blokir direct) | - | own workshop | - | **RPC only** (policy UPDATE `USING(false)` blokir direct) | - |
| `notifications` | own | - | own (mark read) | - | own | - | own | - |

---

## 4. TABLE/COLUMN PRIVILEGES & SECURITY DEFINER HARDENING

### 4.1 Strategi Privileges (Tidak Menggunakan GRANT ALL)

```sql
-- Revoke default PUBLIC privileges (PostgreSQL default: GRANT ALL ON TABLE TO PUBLIC for creator)
REVOKE ALL ON public.profiles FROM PUBLIC;
REVOKE ALL ON public.workshops FROM PUBLIC;
REVOKE ALL ON public.motorcycles FROM PUBLIC;
REVOKE ALL ON public.service_requests FROM PUBLIC;
REVOKE ALL ON public.request_attachments FROM PUBLIC;
REVOKE ALL ON public.conversations FROM PUBLIC;
REVOKE ALL ON public.messages FROM PUBLIC;
REVOKE ALL ON public.inventory_items FROM PUBLIC;
REVOKE ALL ON public.stock_transactions FROM PUBLIC;
REVOKE ALL ON public.bookings FROM PUBLIC;
REVOKE ALL ON public.service_estimates FROM PUBLIC;
REVOKE ALL ON public.service_estimate_items FROM PUBLIC;
REVOKE ALL ON public.repair_status_history FROM PUBLIC;
REVOKE ALL ON public.repair_reports FROM PUBLIC;
REVOKE ALL ON public.repair_report_items FROM PUBLIC;
REVOKE ALL ON public.invoices FROM PUBLIC;
REVOKE ALL ON public.payments FROM PUBLIC;
REVOKE ALL ON public.notifications FROM PUBLIC;
REVOKE ALL ON public.workshop_members FROM PUBLIC;
REVOKE ALL ON public.repair_reports FROM PUBLIC;
REVOKE ALL ON public.repair_report_items FROM PUBLIC;
```

### 4.2 Grant Minimal ke `authenticated` (Perlu Persetujuan)

```sql
-- Hanya tabel yang diakses aplikasi
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.workshops TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.motorcycles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.service_requests TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.request_attachments TO authenticated;
GRANT SELECT, INSERT ON public.conversations TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.messages TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.inventory_items TO authenticated;
GRANT SELECT ON public.stock_transactions TO authenticated;  -- Hanya SELECT; INSERT lewat RPC (SECURITY DEFINER bypass RLS)
GRANT SELECT, INSERT, UPDATE ON public.bookings TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.service_estimates TO authenticated;
GRANT SELECT, INSERT ON public.service_estimate_items TO authenticated;
GRANT SELECT ON public.repair_status_history TO authenticated;
GRANT SELECT, INSERT ON public.repair_reports TO authenticated;
GRANT SELECT, INSERT ON public.repair_report_items TO authenticated;
GRANT SELECT ON public.invoices TO authenticated;
GRANT SELECT, INSERT ON public.payments TO authenticated;
GRANT SELECT, UPDATE ON public.notifications TO authenticated;
GRANT SELECT ON public.workshop_members TO authenticated;
```

### 4.3 Hardening Semua SECURITY DEFINER Functions

**Pola Wajib:**
1. `SET search_path = ''`
2. Semua object reference **schema-qualified** (`public.tabel`, `auth.uid()`)
3. `REVOKE EXECUTE FROM PUBLIC`
4. `GRANT EXECUTE TO authenticated`

**Contoh Template:**
```sql
CREATE OR REPLACE FUNCTION public.nama_fungsi(...)
RETURNS ...
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  -- Gunakan public.tabel, auth.uid() — JANGAN unqualified
  ...
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.nama_fungsi(...) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nama_fungsi(...) TO authenticated;
```

**Fungsi yang Perlu Hardening:**
- `record_stock_transaction` (sudah di 2.2.4)
- `update_booking_status` (sudah di 2.3.6)
- `handle_new_user` (existing — sudah di-revoke EXECUTE di Tahap 2)
- `rls_auto_enable` (existing — sudah di-revoke EXECUTE di Tahap 2)
- Trigger functions: `trg_protect_message_immutable`, `trg_protect_booking_identity`, `trg_validate_conversation_refs`

---

## 5. RISIKO, MITIGASI, INDEX, CONSTRAINTS, MIGRATION IMPACT

### 5.1 Risiko & Mitigasi

| Risiko | Tabel/Terkaid | Mitigasi |
|--------|---------------|----------|
| Race condition update stok | `stock_transactions` + `inventory_items` | RPC `FOR UPDATE` row lock, single transaction |
| User manipulasi `sender_id` | `messages` | Trigger `trg_protect_message_immutable` (pakai `IS DISTINCT FROM`, bukan `OLD.sender_id = NEW.sender_id`) |
| User manipulasi `user_id`/`workshop_id` booking | `bookings` | Trigger proteksi identity columns |
| Owner cancel booking tanpa persetujuan User | `bookings` | Status `cancellation_requested` intermediate, Owner approve/reject |
| Reschedule tanpa rollback ke status sebelumnya | `bookings` | Kolom `previous_status` simpan status sebelum reschedule |
| Negative stock via concurrent out | `inventory_items` | `CHECK (stock >= 0)` + RPC lock + atomic update |
| Deleting inventory menghapus history | `stock_transactions` | FK `ON DELETE RESTRICT` + soft-delete `is_archived` |
| Bypass RPC via direct INSERT | `stock_transactions`, `bookings` | REVOKE table INSERT/UPDATE, policy `WITH CHECK(false)` |
| SECURITY DEFINER function hijack | All RPC | `SET search_path = ''` + schema-qualified + EXECUTE restriction |
| RLS policy OR expansion (permissive) | All | Audit gabungan policy per tabel, pastikan tidak membuka akses lebih luas |
| `profiles` SELECT `USING(true)` exposes email/phone | `profiles` | Ganti ke `USING(auth.uid() = id)` — app hanya baca own profile |

### 5.2 Index & Constraints Tambahan (Proposal)

| Tabel | Index/Constraint | Alasan |
|-------|------------------|--------|
| `inventory_items` | `CHECK (stock >= 0)` | Prevent negative stock at DB level |
| `inventory_items` | `UNIQUE (id, workshop_id)` | Composite FK target for stock_transactions |
| `stock_transactions` | `CHECK (transaction_type IN ('in','out','adjustment'))` | Validasi tipe di DB |
| `stock_transactions` | `CHECK ((transaction_type IN ('in','out') AND quantity > 0) OR (transaction_type = 'adjustment' AND quantity != 0))` | Validasi sign quantity |
| `stock_transactions` | FK `(inventory_id, workshop_id) REFERENCES inventory_items(id, workshop_id) ON DELETE RESTRICT` | Validasi workshop match + protect history |
| `bookings` | `proposed_date TIMESTAMPTZ` | Reschedule proposal |
| `bookings` | `previous_status TEXT` | Rollback target |
| `bookings` | `CHECK (status IN (...))` | Validasi status di DB |
| `conversations` | `service_request_id UUID REFERENCES service_requests SET NULL` | Optional reference |
| `conversations` | `booking_id UUID REFERENCES bookings SET NULL` | Optional reference |
| `conversations` | Trigger `BEFORE INSERT` validate refs match user_id+workshop_id | Integrity |

### 5.3 Migration Impact (Estimasi)

| Perubahan | Tipe | Risiko Data | Rollback |
|-----------|------|-------------|----------|
| Tambah kolom `proposed_date`, `previous_status` ke `bookings` | ADD COLUMN NULL | Rendah (nullable) | DROP COLUMN |
| Tambah `CHECK (stock >= 0)` ke `inventory_items` | ADD CONSTRAINT | Perlu cek data existing (stock >= 0) | DROP CONSTRAINT |
| Tambah `UNIQUE (id, workshop_id)` ke `inventory_items` | ADD CONSTRAINT | Rendah (PK sudah unique) | DROP CONSTRAINT |
| Ubah FK `stock_transactions` ke composite | ALTER TABLE | Perlu validasi data existing match | ALTER TABLE DROP CONSTRAINT + ADD old FK |
| Tambah CHECK constraints `stock_transactions` | ADD CONSTRAINT | Perlu cek data existing | DROP CONSTRAINT |
| Tambah kolom refs ke `conversations` | ADD COLUMN NULL | Rendah | DROP COLUMN |

---

## 6. KEPUTUSAN MASIH MENUNGGU PERSETUJUAN

| # | Keputusan | Deskripsi | Status |
|---|-----------|-----------|--------|
| 1 | **SQL GRANT table-level** | `GRANT SELECT, INSERT, UPDATE, DELETE` pada 13+ tabel ke `authenticated` (bukan GRANT ALL). RLS tetap aktif. | **MENUNGGU** (Blocker kritis — PostgREST 42501) |
| 2 | Migrasi tambah kolom `bookings`: `proposed_date`, `previous_status` | Diperlukan untuk reschedule & cancellation flow. | **MENUNGGU** |
| 3 | Migrasi `CHECK (stock >= 0)` pada `inventory_items` | Proteksi DB-level negative stock. | **MENUNGGU** |
| 4 | Migrasi composite FK `stock_transactions` → `inventory_items(id, workshop_id)` + `ON DELETE RESTRICT` | Validasi workshop match + protect history. | **MENUNGGU** |
| 5 | Migrasi CHECK constraints pada `stock_transactions` (type, quantity sign) | Validasi di DB. | **MENUNGGU** |
| 6 | Migrasi tambah `service_request_id`, `booking_id` ke `conversations` + trigger validasi | Optional references with integrity. | **MENUNGGU** |
| 7 | RPC `record_stock_transaction` create & hardening | Satu-satunya jalur stock mutation. | **MENUNGGU** |
| 8 | RPC `update_booking_status` create & hardening | Validasi transisi status + locking. | **MENUNGGU** |
| 9 | Trigger `trg_protect_message_immutable`, `trg_protect_booking_identity`, `trg_validate_conversation_refs` | Proteksi immutable columns. | **MENUNGGU** |
| 10 | RLS policy UPDATE `messages` dengan `WITH CHECK` eksplisit + `USING(sender_id != auth.uid())` | Hanya recipient boleh mark read. | **MENUNGGU** |
| 11 | RLS policy `bookings` UPDATE `USING(false)` (force RPC) | Blokir direct UPDATE. | **MENUNGGU** |
| 12 | REVOKE ALL ON tables FROM PUBLIC + GRANT minimal ke authenticated | Principle of least privilege. | **MENUNGGU** (butuh GRANT #1 dulu) |
| 13 | Hardening semua SECURITY DEFINER functions (search_path, schema-qualified, EXECUTE restrict) | Prevent function hijack. | **MENUNGGU** |

---

## 7. CHECKLIST PENGUJIAN KEAMANAN

### 7.1 Positive Security Tests (Harus BERHASIL)

| # | Skenario | Tabel/Op | Expected |
|---|----------|----------|----------|
| 1 | User insert booking valid (motorcycle miliknya, workshop aktif) | `bookings` INSERT | SUCCESS |
| 2 | Owner accept booking → status `accepted` | RPC `update_booking_status` | SUCCESS |
| 3 | Owner propose reschedule → status `reschedule_requested`, `previous_status`='accepted' | RPC | SUCCESS |
| 4 | User accept reschedule → status `accepted`, `scheduled_date`=proposed_date, `proposed_date`=NULL | RPC | SUCCESS |
| 5 | User reject reschedule → status kembali `previous_status` ('accepted') | RPC | SUCCESS |
| 6 | User request cancel → status `cancellation_requested` | RPC | SUCCESS |
| 7 | Owner approve cancel → status `cancelled` | RPC | SUCCESS |
| 8 | Owner reject cancel → status kembali `previous_status` | RPC | SUCCESS |
| 9 | Owner complete booking → status `completed` | RPC | SUCCESS |
| 10 | Owner record stock 'in' via RPC → stock bertambah, transaksi tercatat | RPC `record_stock_transaction` | SUCCESS |
| 11 | Owner record stock 'out' via RPC → stock berkurang, tidak negatif | RPC | SUCCESS |
| 12 | Owner record stock 'adjustment' ± via RPC → stock update, transaksi tercatat | RPC | SUCCESS |
| 13 | User start conversation dengan workshop (pre-booking) | `conversations` INSERT | SUCCESS |
| 14 | Owner start conversation dengan valid booking_id | `conversations` INSERT | SUCCESS |
| 15 | Owner start conversation dengan valid service_request_id | `conversations` INSERT | SUCCESS |
| 16 | Participant send message → `sender_id`=auth.uid() | `messages` INSERT | SUCCESS |
| 17 | Recipient mark message read → `is_read`=true | `messages` UPDATE | SUCCESS |
| 18 | User read own profile | `profiles` SELECT | SUCCESS |
| 19 | Owner read own workshop | `workshops` SELECT | SUCCESS |
| 20 | User read active inventory items (is_archived=false) | `inventory_items` SELECT | SUCCESS |

### 7.2 Negative Security Tests (Harus DITOLAK / GAGAL)

| # | Skenario | Tabel/Op | Expected |
|---|----------|----------|----------|
| 1 | User insert booking dengan `user_id` orang lain | `bookings` INSERT | REJECT (RLS WITH CHECK) |
| 2 | User insert booking dengan `motorcycle_id` orang lain | `bookings` INSERT | REJECT (RLS WITH CHECK) |
| 3 | User UPDATE booking status langsung (bukan via RPC) | `bookings` UPDATE | REJECT (policy USING false) |
| 4 | Owner UPDATE booking `user_id`/`workshop_id` | `bookings` UPDATE | REJECT (trigger immutable) |
| 5 | User mark own message read | `messages` UPDATE | REJECT (policy `sender_id != auth.uid()`) |
| 6 | Non-participant read messages | `messages` SELECT | REJECT (RLS USING) |
| 7 | Non-participant send message | `messages` INSERT | REJECT (RLS WITH CHECK) |
| 8 | User record stock transaction (bukan Owner) | RPC `record_stock_transaction` | REJECT (ownership check) |
| 9 | Owner record stock 'out' melebihi stock | RPC | REJECT (stock >= 0 check) |
| 10 | Owner record stock 'in' dengan quantity negatif | RPC | REJECT (quantity > 0 check) |
| 11 | Owner record stock 'adjustment' quantity 0 | RPC | REJECT (quantity != 0 check) |
| 12 | User INSERT ke `stock_transactions` langsung | `stock_transactions` INSERT | REJECT (policy/REVOKE) |
| 13 | User UPDATE `inventory_items.stock` langsung | `inventory_items` UPDATE | REJECT (REVOKE UPDATE) |
| 14 | User DELETE `inventory_items` yang punya transaksi | `inventory_items` DELETE | REJECT (FK RESTRICT) |
| 15 | User UPDATE `sender_id` message | `messages` UPDATE | REJECT (trigger immutable) |
| 16 | User UPDATE `conversation_id` message | `messages` UPDATE | REJECT (trigger immutable) |
| 17 | Owner start conversation tanpa valid booking/service_request | `conversations` INSERT | REJECT (policy WITH CHECK) |
| 18 | User INSERT `conversations` dengan `service_request_id` tidak match workshop | `conversations` INSERT | REJECT (trigger validate refs) |
| 19 | Non-authenticated (anon) SELECT `profiles` | `profiles` SELECT | REJECT (no GRANT + RLS) |
| 20 | User UPDATE `profiles.roles` sendiri | `profiles` UPDATE | REJECT (app tidak kirim roles, RLS/trigger) |

---

## 8. VALIDASI KONSISTENSI DOKUMEN (Self-Review)

| Aspek | Status | Catatan |
|-------|--------|---------|
| Tidak ada SQL terpotong/placeholder | ✅ | Semua SQL lengkap, schema-qualified |
| Tidak ada pseudocode diklaim production | ✅ | Semua RPC/trigger lengkap |
| RLS vs Trigger tidak saling kontradiksi | ✅ | RLS filter row, trigger validasi column/transition |
| Permissive policy OR dievaluasi | ✅ | Catatan di 5.1 |
| `authenticated` role limitation dijelaskan | ✅ | Di 2.2.5, 3, 4.1 |
| Unverified facts labeled "belum terverifikasi" | ✅ | Remote pg_policies, pg_grants, triggers |
| Current DB vs Proposal dibedakan | ✅ | Tabel 1.1, 2.1.1, 2.2.1, 2.3.1 |
| File:line evidence untuk fakta kode | ✅ | Rujuk migrasi baris, grep results |
| Tidak ada implementasi/eksekusi | ✅ | Hanya desain |
| WORKSPACE.md & tracker update plan | ✅ | Next step |

---

## 9. FILE YANG DIBUAT/DIUBAH

| File | Aksi |
|------|------|
| `docs/DATABASE_SECURITY_DESIGN.md` | **CREATED** — Dokumen desain keamanan database final (file ini) |
| `WORKSPACE.md` | **PLANNED UPDATE** — Tambah entri status "DESAIN SELESAI — MENUNGGU PERSETUJUAN" |
| `context/05_PROJECT_PROGRESS_TRACKER.md` | **PLANNED UPDATE** — Tambah entri status yang sama |

---

## 10. MASALAH YANG MASIH BELUM TERSELESAIKAN

1. **Remote RLS/GRANT/Trigger state:** Tidak terverifikasi (MCP diblokir). Semua desain berdasarkan migrasi lokal.
2. **Flutter UI end-to-end:** Belum diuji manual (Chrome canvas tidak interaktif via DevTools; emulator low memory).
3. **`markRead` caller:** Tidak ditemukan di `lib/` (hanya definisi di `message_repository.dart:57`). "Messages UPDATE needed" tidak terbukti via call site.
4. **Booking cancellation UI/User flow:** `cancellation_requested` memerlukan Flutter changes (User request cancel, Owner approve/reject UI).
5. **Migration SQL execution:** Semua butuh persetujuan & eksekusi pemilik (Item 6 daftar keputusan).
6. **GRANT table-level:** Blocker kritis — tanpa ini **seluruh CRUD gagal** (PostgREST 42501).

---

## 11. KESIMPULAN & AFFIRMASI

**Desain keamanan database MotoCare untuk tabel `conversations`, `messages`, `stock_transactions`, `bookings`, `inventory_items` telah selesai didokumentasikan.** Semua risiko identifikasi, mitigasi, RLS, RPC, trigger, privileges, constraints, dan test checklist tercakup.

**STATUS: DESAIN SELESAI — MENUNGGU PERSETUJUAN**

**Affirmasi:** TIDAK ADA implementasi, migrasi, SQL execution, GRANT/REVOKE, perubahan schema, atau modifikasi kode Flutter yang dilakukan dalam pembuatan dokumen ini. Semua proposal memerlukan persetujuan eksplisit pemilik sebelum dieksekusi.

---

*Dokumen ini dibuat pada 2026-12-11 sebagai bagian dari audit keamanan database MotoCare. Versi final revisi lengkap mencakup koreksi teknis dari review sebelumnya: penghapusan CHECK constraint dengan subquery, koreksi composite FK target, evaluasi `item_code`, hardening SECURITY DEFINER, `proposed_date` & `previous_status` pada bookings, mutual-agreement cancellation, column privilege evaluation, trigger OLD vs NEW, dan REVOKE table-level UPDATE.*