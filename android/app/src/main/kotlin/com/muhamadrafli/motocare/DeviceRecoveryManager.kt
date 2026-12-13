package com.muhamadrafli.motocare

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.biometric.BiometricPrompt
import androidx.biometric.BiometricManager.Authenticators
import androidx.fragment.app.FragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.android.FlutterActivity
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.SecureRandom
import java.util.Base64
import java.util.concurrent.Executor
import java.security.spec.MGF1ParameterSpec
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.OAEPParameterSpec
import javax.crypto.spec.PSource
import javax.crypto.spec.SecretKeySpec

class DeviceRecoveryManager private constructor(
  private val activity: FragmentActivity,
  private val messenger: BinaryMessenger,
) {

  private val keyStore: KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
  private val executor: Executor = activity.mainExecutor
  private var channel: MethodChannel? = null

  fun register() {
    channel = MethodChannel(messenger, CHANNEL)
    channel?.setMethodCallHandler { call, result ->
      when (call.method) {
        "registerDevice" -> onRegisterDevice(call, result)
        "testKeyUsage" -> onTestKeyUsage(call, result)
        "authenticateDecrypt" -> onAuthenticateDecrypt(call, result)
        "revokeDevice" -> onRevokeDevice(call, result)
        "checkDeviceKey" -> onCheckDeviceKey(call, result)
        "checkBiometricSupport" -> onCheckBiometricSupport(call, result)
        else -> result.notImplemented()
      }
    }
  }

  private fun onCheckBiometricSupport(call: MethodCall, result: MethodChannel.Result) {
    val biometricManager = androidx.biometric.BiometricManager.from(activity)
    // Cek DEVICE_CREDENTIAL (PIN/pola/sandi layar) sebagai jalur utama pada
    // API 30+, plus BIOMETRIC_STRONG. Tanpa ini, perangkat PIN-only (mis.
    // S23 Ultra tanpa fingerprint) salah dilaporkan "Belum terdaftar".
    val authenticators: Int =
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        Authenticators.BIOMETRIC_STRONG or Authenticators.DEVICE_CREDENTIAL
      } else {
        Authenticators.BIOMETRIC_STRONG
      }
    val status = biometricManager.canAuthenticate(authenticators)

    val supported = (status == androidx.biometric.BiometricManager.BIOMETRIC_SUCCESS)
    result.success(supported)
  }

  fun dispose() {
    channel?.setMethodCallHandler(null)
    channel = null
  }

  private fun onRegisterDevice(call: MethodCall, result: MethodChannel.Result) {
    try {
      val userId = call.argument<Int>("user_id") ?: error("missing user_id")
      val deviceId = call.argument<String>("device_id") ?: error("missing device_id")
      val alias = "motocare_device_${userId}_${escapeKeyAlias(deviceId)}"

      if (keyStore.containsAlias(alias)) {
        // Alias sudah ada: pakai kembali public key yang tersimpan (tidak membuat key baru).
        // Self-test dekripsi (CryptoObject) dilakukan saat pengguna menekan "Pulihkan Akses"
        // atau tombol uji — bukan otomatis di sini (privat key butuh autentikasi).
        val existingCipher = reuseExistingKey(alias, userId, deviceId)
        if (existingCipher != null) {
          result.success(mapOf(
            "alias" to alias,
            "device_id" to deviceId,
            "encrypted_recovery_secret" to existingCipher,
            "nonce" to Base64.getEncoder().encodeToString(ByteArray(0)),
            "keystore_backed" to when {
              isHardwareBacked(alias) -> "tee"
              else -> "software"
            },
            "reusedKey" to true,
          ))
          return
        }
        result.error("key_invalidated", "Kunci perangkat tidak lagi dapat dipakai. Daftarkan ulang perangkat.", null)
        return
      }

      // Lakukan key generation dengan urutan fallback agar emulator (software-backed)
      // dan perangkat tanpa StrongBox tetap dapat terdaftar.
      var specBuilder = KeyGenParameterSpec.Builder(
        alias,
        KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
      )
        .setKeySize(2048)
        .setDigests(KeyProperties.DIGEST_SHA256)
        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_RSA_OAEP)
        .setUserAuthenticationRequired(true)
        .setInvalidatedByBiometricEnrollment(true)

      // KUNCI BARU: pastikan DEVICE_CREDENTIAL (PIN/pola/sandi layar) diizinkan
      // di samping BIOMETRIC_STRONG (API 30+). Tanpa ini, key tidak bisa
      // di-autentikasi lewat PIN, hanya fingerprint — menyebabkan
      // InvalidKeyException saat dekripsi di perangkat yang tidak punya
      // fingerprint.
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        specBuilder.setUserAuthenticationParameters(
          0, // 0 = validasi wajib setiap operasi, tidak ada idle timeout
          KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL
        )
      }

      val useStrongBox = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P
      var strongBoxAttempted = false

      // 1. Coba StrongBox jika tersedia.
      if (useStrongBox) {
        strongBoxAttempted = true
        try {
          specBuilder.setIsStrongBoxBacked(true)
          generateAndFinalize(alias, userId, deviceId, specBuilder.build(), result, true)
          return
        } catch (e: Exception) {
          android.util.Log.e("DeviceRecoveryManager",
            "StrongBox gagal, coba fallback: ${e.message}")
          // Diagnostik aman: jenis exception + alias saja (bukan isi key/ciphertext).
          android.util.Log.e("DeviceRecoveryManager",
              "StrongBox cause: ${e.javaClass.simpleName} / cause=${
                e.cause?.javaClass?.simpleName
              } / alias=$alias / sdk=${Build.VERSION.SDK_INT} / hw=${Build.HARDWARE}")
          // JANGAN hapus alias di sini: kegagalan StrongBox tidak membuktikan key
          // lain tidak valid, dan key lama (jika ada) tetap harus dipertahankan.
        }
      }

      // 2. Fallback: Android Keystore tanpa StrongBox (TEE / software-backed).
      try {
        generateAndFinalize(alias, userId, deviceId, specBuilder.build(), result, false)
        return
      } catch (e: Exception) {
        android.util.Log.e("DeviceRecoveryManager",
              "Keystore fallback gagal: ${e.message}")
        // Diagnostik aman: jenis exception + alias saja.
        android.util.Log.e("DeviceRecoveryManager",
            "Keystore fallback cause: ${e.javaClass.simpleName} / cause=${
              e.cause?.javaClass?.simpleName
            } / alias=$alias / sdk=${Build.VERSION.SDK_INT} / hw=${Build.HARDWARE}")
        val msg = if (strongBoxAttempted && e is java.security.InvalidAlgorithmParameterException) {
          "StrongBox tidak didukung oleh perangkat ini. Coba perangkat lain atau gunakan emulator tanpa StrongBox."
        } else {
          e.message ?: "Keystore gagal diproses."
        }
        result.error("keystore_error", msg, null)
      }
    } catch (e: Exception) {
      android.util.Log.e("DeviceRecoveryManager", "Argumen registrasi tidak valid: ${e.message}")
      result.error("keystore_error", e.message ?: "Keystore gagal diproses.", null)
    }
  }

  /**
   * Alias sudah ada di Keystore: jangan buat key baru. Ambil public key dari
   * certificate yang tersimpan dan enkripsi payload baru dengan format hybrid
   * yang sama seperti generateAndFinalize, sehingga record SQLite bisa
   * direkonsiliasi tanpa mengubah private key.
   *
   * Mengembalikan null bila public key tidak bisa diambil (alias rusak).
   */
  private fun reuseExistingKey(alias: String, userId: Int, deviceId: String): String? {
    return try {
      val publicKey = keyStore.getCertificate(alias)?.publicKey ?: return null
      encryptRecoverySecret(publicKey, userId, deviceId)
    } catch (e: Exception) {
      android.util.Log.e("DeviceRecoveryManager",
          "reuseExistingKey gagal: ${e.javaClass.simpleName} / alias=$alias")
      null
    }
  }

  /**
   * Self-test enkripsi + dekripsi untuk membuktikan private key benar-benar
   * dapat dipakai: enkripsi memakai public key, dekripsi wajib lewat
   * BiometricPrompt.CryptoObject (private key + autentikasi Android).
   *
   * Dijalankan HANYA saat pengguna memulai aksi yang membutuhkan private key
   * (tidak otomatis saat halaman dibuka).
   *
   * Hasil: "valid" | "invalid" | "cancelled" | "failed"
   */
  private fun onTestKeyUsage(call: MethodCall, result: MethodChannel.Result) {
    val alias = call.argument<String>("alias") ?: error("missing alias")
    try {
      if (!keyStore.containsAlias(alias)) {
        result.success(mapOf("status" to "missing"))
        return
      }
      val privateKey = keyStore.getKey(alias, null)
        ?: run { result.success(mapOf("status" to "invalid")); return }
      val publicKey = keyStore.getCertificate(alias)?.publicKey
        ?: run { result.success(mapOf("status" to "invalid")); return }

      // 1) Enkripsi dengan public key (membuktikan public key berfungsi).
      val probe = "motocare-key-selftest".toByteArray(Charsets.UTF_8)
      val encCipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
      encCipher.init(Cipher.ENCRYPT_MODE, publicKey, oaepParams())
      val probeCiphertext = encCipher.doFinal(probe)

      // 2) Dekripsi dengan private key via CryptoObject (membuktikan private key hidup).
      val decCipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
      decCipher.init(Cipher.DECRYPT_MODE, privateKey, oaepParams())
      val cryptoObject = BiometricPrompt.CryptoObject(decCipher)

      val callback = object : BiometricPrompt.AuthenticationCallback() {
        override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
          // Pisahkan pembatalan/tidak tersedia dari kegagalan autentikasi.
          // Pembatalan TIDAK berarti private key rusak.
          val status = when (errorCode) {
            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
            BiometricPrompt.ERROR_USER_CANCELED -> "cancelled"
            BiometricPrompt.ERROR_TIMEOUT,
            BiometricPrompt.ERROR_LOCKOUT,
            BiometricPrompt.ERROR_LOCKOUT_PERMANENT -> "authentication_failed"
            BiometricPrompt.ERROR_NO_BIOMETRICS,
            BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL,
            BiometricPrompt.ERROR_HW_NOT_PRESENT,
            BiometricPrompt.ERROR_HW_UNAVAILABLE -> "keystore_error"
            else -> "authentication_failed"
          }
          result.success(mapOf("status" to status))
        }

        override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
          try {
            val cipherForOp = authResult.cryptoObject?.cipher
              ?: run { result.success(mapOf("status" to "invalid")); return }
            val decrypted = cipherForOp.doFinal(probeCiphertext)
            val ok = decrypted.contentEquals(probe)
            result.success(mapOf(
              "status" to if (ok) "valid" else "invalid",
              "hardwareBacked" to isHardwareBacked(alias),
            ))
          } catch (e: java.security.InvalidKeyException) {
            result.success(mapOf("status" to "invalid"))
          } catch (e: Exception) {
            android.util.Log.e("DeviceRecoveryManager",
                "self-test dekripsi gagal: ${e.javaClass.simpleName} / alias=$alias")
            result.success(mapOf("status" to "invalid"))
          }
        }

        override fun onAuthenticationFailed() {
          // Percobaan gagal (mis. PIN salah) — bukan kegagalan kunci.
          // Pemanggil tetap boleh mencoba lagi; hanya berhenti pada lockout
          // yang dikembalikan sebagai authentication_failed.
          result.success(mapOf("status" to "authentication_failed"))
        }
      }

      val promptInfo = BiometricPrompt.PromptInfo.Builder()
        .setTitle("Verifikasi Kunci Perangkat")
        .setSubtitle("Masukkan PIN/pola layar atau gunakan sidik jari")
        .setConfirmationRequired(false)
        .setAllowedAuthenticators(authenticators())
        .build()

      BiometricPrompt(activity, executor, callback)
        .authenticate(promptInfo, cryptoObject)
    } catch (e: java.security.InvalidKeyException) {
      result.success(mapOf("status" to "invalid"))
    } catch (e: Exception) {
      android.util.Log.e("DeviceRecoveryManager",
          "self-test gagal: ${e.javaClass.simpleName} / alias=$alias")
      result.success(mapOf("status" to "invalid"))
    }
  }

  private fun oaepParams(): OAEPParameterSpec = OAEPParameterSpec(
    "SHA-256", "MGF1", MGF1ParameterSpec("SHA-256"), PSource.PSpecified.DEFAULT
  )

  /**
   * Metode autentikasi yang diizinkan: PIN/pola/sandi layar (DEVICE_CREDENTIAL)
   * sebagai metode utama yang selalu bisa dipakai, plus biometrik kuat sebagai opsi.
   * DEVICE_CREDENTIAL hanya tersedia sejak API 30; di bawah itu hanya biometrik.
   */
  private fun authenticators(): Int =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      Authenticators.BIOMETRIC_STRONG or Authenticators.DEVICE_CREDENTIAL
    } else {
      Authenticators.BIOMETRIC_STRONG
    }

  /**
   * Enkripsi payload pemulihan dengan public key (hybrid AES-256-GCM + RSA-OAEP).
   * Faktor: format identik dengan generateAndFinalize agar dua jalur interoperabel.
   */
  private fun encryptRecoverySecret(
    publicKey: java.security.PublicKey,
    userId: Int,
    deviceId: String,
  ): String {
    val aesKey = ByteArray(32).also { SecureRandom().nextBytes(it) }
    val iv = ByteArray(12).also { SecureRandom().nextBytes(it) }
    val createdAt = java.time.Instant.now().toString()
    val payload = """
      {"v":1,"p":"drv1","u":$userId,"d":"${jsonEscape(deviceId)}","n":"base64-iv","t":"$createdAt"}
    """.trimIndent()

    val aesSecretKey = SecretKeySpec(aesKey, "AES")
    val aesCipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
      init(Cipher.ENCRYPT_MODE, aesSecretKey, GCMParameterSpec(128, iv))
    }
    val aesEncrypted = aesCipher.doFinal(payload.toByteArray(Charsets.UTF_8))

    val rsaCipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
    rsaCipher.init(Cipher.ENCRYPT_MODE, publicKey, oaepParams())
    val wrappedKey = rsaCipher.doFinal(aesKey)

    val hybridBlob = wrappedKey + iv + aesEncrypted
    return "hybrid:v1:" + Base64.getEncoder().encodeToString(hybridBlob)
  }

  private fun generateAndFinalize(
    alias: String,
    userId: Int,
    deviceId: String,
    spec: KeyGenParameterSpec,
    result: MethodChannel.Result,
    strongBoxRequested: Boolean,
  ) {
    try {
      val publicKey: java.security.PublicKey
      if (keyStore.containsAlias(alias)) {
      // Rekonsiliasi aman: kunci sudah valid di Keystore (migrasi/record DB belum lengkap)
      publicKey = keyStore.getCertificate(alias)?.publicKey
        ?: error("kunci keystore tidak valid")
    } else {
      val kpg = KeyPairGenerator.getInstance("RSA", "AndroidKeyStore")
      kpg.initialize(spec)
      android.util.Log.d("DeviceRecoveryManager",
          "Generating RSA key (alias=$alias, strongBox=$strongBoxRequested, sdk=${Build.VERSION.SDK_INT}, hw=${Build.HARDWARE})")
      publicKey = kpg.generateKeyPair().public
    }

    // Hybrid encryption (aman untuk payload apa pun, tidak terbatas 190 byte RSA):
    // 1) AES-256-GCM mengenkripsi payload JSON (ciphertext + 128-bit auth tag).
    // 2) RSA-2048 OAEP(SHA-256/MGF1-SHA256) membungkus kunci AES 32-byte.
    // 3) IV/nonce AES 12-byte digenerate SecureRandom (unik per registrasi).
    // Format hasil: "hybrid:v1:" + Base64(wrappedKey || iv || ciphertext+tag).
    // Record lama (tanpa prefix) tetap bisa didekripsi lewat jalur legacy
    // di onAuthenticateDecrypt (kecuali record terpotong → error jelas).
    val aesKey = ByteArray(32).also { SecureRandom().nextBytes(it) }
    val iv = ByteArray(12).also { SecureRandom().nextBytes(it) }
    val createdAt = java.time.Instant.now().toString()
    val payload = """
      {"v":1,"p":"drv1","u":$userId,"d":"${jsonEscape(deviceId)}","n":"base64-iv","t":"$createdAt"}
    """.trimIndent()

    val aesSecretKey = SecretKeySpec(aesKey, "AES")
    val aesCipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
      init(Cipher.ENCRYPT_MODE, aesSecretKey, GCMParameterSpec(128, iv))
    }
    val aesEncrypted = aesCipher.doFinal(payload.toByteArray(Charsets.UTF_8))

    val rsaCipher = Cipher.getInstance("RSA/ECB/OAEPWithSHA256AndMGF1Padding")
    val rsaParams = OAEPParameterSpec(
      "SHA-256", "MGF1", MGF1ParameterSpec("SHA-256"), PSource.PSpecified.DEFAULT
    )
    rsaCipher.init(Cipher.ENCRYPT_MODE, publicKey, rsaParams)
    val wrappedKey = rsaCipher.doFinal(aesKey)

    val hybridBlob = wrappedKey + iv + aesEncrypted
    val secretValue = "hybrid:v1:" + Base64.getEncoder().encodeToString(hybridBlob)

    result.success(mapOf(
      "alias" to alias,
      "device_id" to deviceId,
      "encrypted_recovery_secret" to secretValue,
      "nonce" to Base64.getEncoder().encodeToString(iv),
      // Bedakan status kunci: StrongBox (jalur pertama), TEE (hardware-backed
      // tapi bukan StrongBox), atau software-backed (emulator/device tanpa secure
      // hardware). Dipakai UI untuk menampilkan status keamanan yang akurat.
      "keystore_backed" to when {
          strongBoxRequested -> "strongbox"
          isHardwareBacked(alias) -> "tee"
          else -> "software"
        },
    ))
  } catch (e: Exception) {
    result.error("keystore_error", e.message ?: "Keystore gagal", null)
  }
}

  /**
   * Cek apakah kunci alias ada di hardware-backed Keystore (TEE/StrongBox)
   * menggunakan KeyInfo.isInsideSecureHardware (API 23+). Return false bila
   * software-backed, alias tidak ada, atau perangkat tidak mendukung API.
   */
  private fun isHardwareBacked(alias: String): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
    return try {
      val key = keyStore.getKey(alias, null) ?: return false
      val factory = java.security.KeyFactory.getInstance(key.algorithm, "AndroidKeyStore")
      val keyInfo = factory.getKeySpec(key, android.security.keystore.KeyInfo::class.java)
      keyInfo.isInsideSecureHardware
    } catch (e: Exception) {
      android.util.Log.w("DeviceRecoveryManager", "Cek hardware-backed gagal: ${e.message}")
      false
    }
  }

  private fun onAuthenticateDecrypt(call: MethodCall, result: MethodChannel.Result) {
    try {
      val userId = call.argument<Int>("user_id") ?: error("missing user_id")
      val deviceId = call.argument<String>("device_id") ?: error("missing device_id")
      val alias = call.argument<String>("alias") ?: error("missing alias")
      val encryptedB64 = call.argument<String>("encrypted_recovery_secret")
          ?: error("missing encrypted_recovery_secret")

      if (!keyStore.containsAlias(alias)) {
        result.error("device_key_not_found", "Kunci perangkat tidak ditemukan di Keystore.", null)
        return
      }

      val privateKey = keyStore.getKey(alias, null) ?: error("private key tidak tersedia")

      // Deteksi format hybrid:v1 (RSA-wrapped AES key + GCM) vs legacy (RSA langsung).
      val isHybrid = encryptedB64.startsWith("hybrid:v1:")
      val plainEncrypted: ByteArray = if (isHybrid) {
        Base64.getDecoder().decode(encryptedB64.removePrefix("hybrid:v1:"))
      } else {
        Base64.getDecoder().decode(encryptedB64)
      }

      val rsaCipher = Cipher.getInstance("RSA/ECB/OAEPWithSHA256AndMGF1Padding")
      val rsaParams = OAEPParameterSpec(
        "SHA-256", "MGF1", MGF1ParameterSpec("SHA-256"), PSource.PSpecified.DEFAULT
      )
      try {
        rsaCipher.init(Cipher.DECRYPT_MODE, privateKey, rsaParams)
      } catch (e: Exception) {
        android.util.Log.e("DeviceRecoveryManager", "DIAG_CRITICAL: rsaCipher.init failed: ${e.javaClass.name} / message=${e.message} / cause=${e.cause?.javaClass?.name}")
        throw e
      }

      // Untuk hybrid, RSA cipher hanya digunakan untuk unwrap kunci AES (256-byte).
      // GCM cipher diinisialisasi setelah BiometricPrompt sukses dan kunci AES terbuka.
      val hybridTriple: Triple<ByteArray, ByteArray, ByteArray>? = if (isHybrid) {
        val wrappedKeyLen = 256 // 2048-bit RSA → 256-byte wrapped key
        if (plainEncrypted.size < wrappedKeyLen + 12 + 16) {
          result.error("ciphertext_invalid", "Ciphertext hybrid terpotong atau rusak.", null)
          return
        }
        val wrappedKey = plainEncrypted.copyOfRange(0, wrappedKeyLen)
        val iv = plainEncrypted.copyOfRange(wrappedKeyLen, wrappedKeyLen + 12)
        val gcmCiphertext = plainEncrypted.copyOfRange(wrappedKeyLen + 12, plainEncrypted.size)
        Triple(wrappedKey, iv, gcmCiphertext)
      } else null

      // Diagnostik aman: baca KeyInfo tanpa menampilkan materi kunci/ciphertext.
      try {
        val factory = java.security.KeyFactory.getInstance(privateKey.algorithm, "AndroidKeyStore")
        val keyInfo = factory.getKeySpec(privateKey, android.security.keystore.KeyInfo::class.java)
        android.util.Log.d("DeviceRecoveryManager",
          "DIAG_KEYINFO: api=${Build.VERSION.SDK_INT} / userAuthRequired=${keyInfo.isUserAuthenticationRequired} / insideSecureHw=${keyInfo.isInsideSecureHardware}")
      } catch (e: Exception) {
        android.util.Log.w("DeviceRecoveryManager", "KeyInfo diagnostics failed: ${e.message}")
      }

      val cryptoObject = BiometricPrompt.CryptoObject(rsaCipher)
      val callback = object : BiometricPrompt.AuthenticationCallback() {
        override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
          when (errorCode) {
            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
            BiometricPrompt.ERROR_USER_CANCELED ->
              result.error("user_cancelled", "Autentikasi dibatalkan pengguna.", null)
            BiometricPrompt.ERROR_TIMEOUT,
            BiometricPrompt.ERROR_LOCKOUT,
            BiometricPrompt.ERROR_LOCKOUT_PERMANENT ->
              result.error("auth_failed", "Autentikasi gagal atau dicabut sistem.", null)
            else ->
              result.error("auth_error", "$errorCode: $errString", null)
          }
        }

        override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
          try {
            val cipherForOp = authResult.cryptoObject?.cipher
            if (cipherForOp == null) {
              result.error("crypto_error", "CipherObject tidak tersedia.", null)
              return
            }

            val decrypted: ByteArray = if (isHybrid) {
              val (wrappedKey, iv, gcmCiphertext) = hybridTriple!!
              val aesKeyBytes = cipherForOp.doFinal(wrappedKey)
              val gcmCipher = Cipher.getInstance("AES/GCM/NoPadding")
              gcmCipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(aesKeyBytes, "AES"), GCMParameterSpec(128, iv))
              gcmCipher.doFinal(gcmCiphertext)
            } else {
              cipherForOp.doFinal(plainEncrypted)
            }

            val payload = parseFlatJson(String(decrypted, Charsets.UTF_8))

            // Kompatibilitas: payload baru (kunci pendek v/p/u/d/n) dan
            // payload legacy lama (kunci panjang v/purpose/user_id/device_id/nonce).
            val purpose = payload["p"] ?: payload["purpose"]
            val payloadUserId = payload["u"] ?: payload["user_id"]
            val payloadDeviceId = payload["d"] ?: payload["device_id"]
            val payloadNonce = payload["n"] ?: payload["nonce"]

            if (payload["v"] != "1") {
              result.error("payload_invalid", "Versi payload tidak valid.", null)
              return
            }
            if (purpose != "drv1" && purpose != "device_recovery_reset_v1") {
              result.error("payload_invalid", "Tujuan payload tidak valid.", null)
              return
            }
            if (payloadUserId != userId.toString()) {
              result.error("user_id_mismatch", "user_id pada kunci tidak cocok dengan permintaan.", null)
              return
            }
            if (payloadDeviceId != deviceId) {
              result.error("device_id_mismatch", "Device ID pada kunci tidak cocok dengan permintaan.", null)
              return
            }

            result.success(mapOf("ok" to true, "nonce" to payloadNonce))
          } catch (e: javax.crypto.AEADBadTagException) {
            result.error("ciphertext_invalid", "Ciphertext GCM rusak atau tag tidak cocok.", null)
          } catch (e: javax.crypto.BadPaddingException) {
            result.error("ciphertext_invalid", "Ciphertext telah dimodifikasi atau rusak.", null)
          } catch (e: android.security.keystore.KeyPermanentlyInvalidatedException) {
            result.error(
              "key_invalidated",
              "Kunci perangkat terinvalidasi permanen (penguncian layar/biometrik diubah). Gunakan Recovery Code.",
              null,
            )
          } catch (e: android.security.keystore.UserNotAuthenticatedException) {
            result.error(
              "user_not_authenticated",
              "Autentikasi pengguna diperlukan.",
              null,
            )
          } catch (e: java.security.InvalidKeyException) {
            result.error(
              "key_auth_not_authorized",
              "Kunci belum diotorisasi untuk kredensial perangkat ini atau parameter autentikasi tidak cocok.",
              null,
            )
          } catch (e: java.security.KeyStoreException) {
            result.error(
              "keystore_error",
              "Android Keystore gagal diproses: ${e.javaClass.simpleName}",
              null,
            )
          } catch (e: Exception) {
            android.util.Log.e("DeviceRecoveryManager",
                "dekripsi gagal: ${e.javaClass.simpleName} / cause=${e.cause?.javaClass?.simpleName} / alias=$alias")
            result.error("decrypt_error", e.message ?: "Dekripsi gagal", null)
          }
        }

        override fun onAuthenticationFailed() {
          result.error("auth_failed", "Autentikasi biometrik gagal.", null)
        }
      }

      val authenticators: Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
          // API 30+: BiometricPrompt mendukung kredensial perangkat (PIN/pola/sandi).
          Authenticators.BIOMETRIC_STRONG or Authenticators.DEVICE_CREDENTIAL
        } else {
          // API < 30: DEVICE_CREDENTIAL tidak didukung; biometrik saja.
          Authenticators.BIOMETRIC_STRONG
        }

      val promptInfo = BiometricPrompt.PromptInfo.Builder()
        .setTitle("Pemulihan Perangkat MotoCare")
        .setSubtitle("Verifikasi sidik jari atau kredensial layar Android")
        .setConfirmationRequired(false)
        .setAllowedAuthenticators(authenticators)
        .build()

      BiometricPrompt(activity, executor, callback)
        .authenticate(promptInfo, cryptoObject)
    } catch (e: android.security.keystore.KeyPermanentlyInvalidatedException) {
      result.error(
        "key_invalidated",
        "Kunci perangkat terinvalidasi permanen (penguncian layar/biometrik diubah). Gunakan Recovery Code.",
        null,
      )
    } catch (e: android.security.keystore.UserNotAuthenticatedException) {
      result.error(
        "user_not_authenticated",
        "Autentikasi pengguna diperlukan.",
        null,
      )
    } catch (e: java.security.InvalidKeyException) {
      result.error(
        "key_auth_not_authorized",
        "Kunci belum diotorisasi untuk kredensial perangkat ini atau parameter autentikasi tidak cocok.",
        null,
      )
    } catch (e: Exception) {
      result.error("crypto_error", e.message ?: "Kesalahan kriptografi", null)
    }
  }

  private fun onRevokeDevice(call: MethodCall, result: MethodChannel.Result) {
    val alias = call.argument<String>("alias") ?: error("missing alias")
    try {
      keyStore.deleteEntry(alias)
    } catch (_: Exception) {
      // Pencabutan logis tetap diurus user_devices.is_revoked di SQLite.
    }
    result.success(mapOf("revoked" to true))
  }

  private fun onCheckDeviceKey(call: MethodCall, result: MethodChannel.Result) {
    val alias = call.argument<String>("alias") ?: error("missing alias")
    val exists = keyStore.containsAlias(alias)
    if (!exists) {
      result.success(mapOf("exists" to false, "hardwareBacked" to false, "keyUsable" to false))
      return
    }
    val hardwareBacked = isHardwareBacked(alias)
    // keyUsable = EXISTS && dapat mendapatkan private key (belum diuji self-test otomatis).
    // Self-test penuh (enkripsi + dekripsi via CryptoObject) dieksekusi saat aksi eksplisit.
    val keyAvailable = try {
      keyStore.getKey(alias, null) != null
    } catch (_: Exception) {
      false
    }
    result.success(mapOf(
      "exists" to true,
      "hardwareBacked" to hardwareBacked,
      "keyUsable" to keyAvailable
    ))
  }

  private fun escapeKeyAlias(value: String): String = value.replace("'", "''")

  private fun jsonEscape(value: String): String =
      value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r")

  private fun parseFlatJson(json: String): Map<String, String> {
    val map = mutableMapOf<String, String>()
    Regex("\"([^\"]+)\"\\s*:\\s*\"([^\"]*)\"").findAll(json).forEach {
      val key = it.groups[1]?.value ?: return@forEach
      val value = it.groups[2]?.value ?: return@forEach
      map[key] = value
    }
    Regex("\"([^\"]+)\"\\s*:\\s*([0-9]+)").findAll(json).forEach {
      val key = it.groups[1]?.value ?: return@forEach
      val value = it.groups[2]?.value ?: return@forEach
      map[key] = value
    }
    return map
  }

  companion object {
    private const val CHANNEL = "com.muhamadrafli.motocare/device_recovery"
    private const val CIPHER_TRANSFORMATION = "RSA/ECB/OAEPWithSHA256AndMGF1Padding"
    private const val PAYLOAD_VERSION = 1
    private const val PAYLOAD_PURPOSE = "device_recovery_reset_v1"

    fun create(activity: FragmentActivity, messenger: BinaryMessenger): DeviceRecoveryManager =
        DeviceRecoveryManager(activity, messenger)
  }
}
