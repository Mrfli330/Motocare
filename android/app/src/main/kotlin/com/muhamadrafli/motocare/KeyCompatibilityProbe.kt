package com.muhamadrafli.motocare

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Log
import java.security.KeyPairGenerator
import java.security.KeyStore

/**
 * Probe diagnostik untuk mereproduksi kegagalan dekripsi RSA di Android Keystore.
 *
 * Membuat 2 alias kunci:
 *   - ALIAS_NO_PIN: KeyGenParameterSpec TANPA setUserAuthenticationParameters(AUTH_DEVICE_CREDENTIAL)
 *     (model kunci lama)
 *   - ALIAS_WITH_PIN: KeyGenParameterSpec DENGAN setUserAuthenticationParameters (API 30+)
 *
 * Lalu mencoba inisialisasi Cipher DECRYPT_MODE tanpa BiometricPrompt → menampilkan
 * exception ASLI (KeyPermanentlyInvalidatedException, UserNotAuthenticatedException,
 * InvalidKeyException, dll.) ke logcat tag KeyCompatibilityProbe.
 */
object KeyCompatibilityProbe {

  private const val TAG = "KeyCompatibilityProbe"
  private const val ALIAS_NO_PIN = "probe_old_key_no_pin_auth"
  private const val ALIAS_WITH_PIN = "probe_new_key_with_pin_auth"

  fun probe(activity: androidx.fragment.app.FragmentActivity) {
    Log.e(TAG, "=== DIAGNOSTIC: Keystore PIN Authentication Probe ===")
    Log.e(TAG, "Device SDK=${Build.VERSION.SDK_INT}, HW=${Build.HARDWARE}")

    try {
      val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

      if (!keyStore.containsAlias(ALIAS_NO_PIN)) {
        generateKey(keyStore, ALIAS_NO_PIN, withPinAuth = false)
        Log.e(TAG, "Created $ALIAS_NO_PIN (no PIN auth)")
      }
      if (!keyStore.containsAlias(ALIAS_WITH_PIN)) {
        generateKey(keyStore, ALIAS_WITH_PIN, withPinAuth = true)
        Log.e(TAG, "Created $ALIAS_WITH_PIN (with PIN auth)")
      }

      Log.e(TAG, "=== Testing old key ($ALIAS_NO_PIN) with DEVICE_CREDENTIAL ===")
      tryDecryptWithDeviceCredential(keyStore, ALIAS_NO_PIN)

      Log.e(TAG, "=== Testing new key ($ALIAS_WITH_PIN) with DEVICE_CREDENTIAL ===")
      tryDecryptWithDeviceCredential(keyStore, ALIAS_WITH_PIN)

      Log.e(TAG, "=== Probe Complete ===")
    } catch (e: Exception) {
      Log.e(TAG, "Probe failed: ${e.javaClass.simpleName}: ${e.message}")
    }
  }

  private fun generateKey(
    keyStore: KeyStore,
    alias: String,
    withPinAuth: Boolean
  ) {
    val kpg = KeyPairGenerator.getInstance("RSA", "AndroidKeyStore")
    val specBuilder = KeyGenParameterSpec.Builder(
      alias,
      KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
    )
      .setKeySize(2048)
      .setDigests(KeyProperties.DIGEST_SHA256)
      .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_RSA_OAEP)
      .setUserAuthenticationRequired(true)
      .setInvalidatedByBiometricEnrollment(true)

    if (withPinAuth && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      specBuilder.setUserAuthenticationParameters(
        0,
        KeyProperties.AUTH_DEVICE_CREDENTIAL
      )
    }

    kpg.initialize(specBuilder.build())
    kpg.generateKeyPair()
  }

  private fun tryDecryptWithDeviceCredential(keyStore: KeyStore, alias: String) {
    val privateKey = keyStore.getKey(alias, null)
      ?: run {
        Log.e(TAG, "Private key not available for $alias")
        return
      }

    val cipher = javax.crypto.Cipher.getInstance("RSA/ECB/OAEPWithSHA256AndMGF1Padding")
    try {
      cipher.init(javax.crypto.Cipher.DECRYPT_MODE, privateKey)
      Log.e(TAG, "SUCCESS: cipher.init() for $alias")
    } catch (e: android.security.keystore.KeyPermanentlyInvalidatedException) {
      Log.e(TAG, "DIAG: $alias → KeyPermanentlyInvalidatedException: ${e.message}")
    } catch (e: android.security.keystore.UserNotAuthenticatedException) {
      Log.e(TAG, "DIAG: $alias → UserNotAuthenticatedException: ${e.message}")
    } catch (e: java.security.InvalidKeyException) {
      Log.e(TAG, "DIAG: $alias → InvalidKeyException: ${e.message}")
    } catch (e: Exception) {
      Log.e(TAG, "DIAG: $alias → ${e.javaClass.simpleName}: ${e.message}")
    }
  }
}
