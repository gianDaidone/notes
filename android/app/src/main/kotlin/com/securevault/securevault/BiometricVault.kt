package com.securevault.securevault

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Custodisce una copia della master key, cifrata con una chiave del Keystore che
 * il sistema rende utilizzabile solo dopo un riconoscimento biometrico.
 *
 * Se vengono registrate nuove impronte la chiave decade: serve di nuovo il PIN.
 */
class BiometricVault(private val activity: FragmentActivity) {
    private val prefs = activity.getSharedPreferences("biometric_vault", Context.MODE_PRIVATE)

    fun isAvailable(): Boolean =
        BiometricManager.from(activity).canAuthenticate(BIOMETRIC_STRONG) ==
            BiometricManager.BIOMETRIC_SUCCESS

    fun isEnabled(): Boolean = prefs.contains(BLOB)

    fun save(secret: String, result: MethodChannel.Result) {
        val cipher = try {
            // Sempre una chiave nuova: quella precedente potrebbe essere decaduta.
            Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, createKey()) }
        } catch (e: Exception) {
            clear()
            return result.error("failed", e.message, null)
        }
        // La copia precedente era cifrata con la chiave appena sostituita.
        prefs.edit().clear().apply()
        authenticate(cipher, "Attiva lo sblocco biometrico", "Annulla", result) {
            val blob = it.doFinal(secret.toByteArray())
            prefs.edit().putString(IV, encode(it.iv)).putString(BLOB, encode(blob)).apply()
            null
        }
    }

    fun read(result: MethodChannel.Result) {
        val iv = prefs.getString(IV, null)
        val blob = prefs.getString(BLOB, null)
        val key = keyStore().getKey(ALIAS, null) as SecretKey?
        if (iv == null || blob == null || key == null) {
            clear()
            return result.error("invalidated", null, null)
        }
        val cipher = try {
            Cipher.getInstance(TRANSFORMATION).apply {
                init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, decode(iv)))
            }
        } catch (e: KeyPermanentlyInvalidatedException) {
            clear()
            return result.error("invalidated", e.message, null)
        } catch (e: Exception) {
            return result.error("failed", e.message, null)
        }
        authenticate(cipher, "Sblocca SecureVault", "Usa il PIN", result) {
            String(it.doFinal(decode(blob)))
        }
    }

    fun clear() {
        prefs.edit().clear().apply()
        keyStore().deleteEntry(ALIAS)
    }

    private fun authenticate(
        cipher: Cipher,
        title: String,
        cancelLabel: String,
        result: MethodChannel.Result,
        onSuccess: (Cipher) -> String?,
    ) {
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) {
                val value = try {
                    onSuccess(auth.cryptoObject!!.cipher!!)
                } catch (e: Exception) {
                    return result.error("failed", e.message, null)
                }
                result.success(value)
            }

            override fun onAuthenticationError(code: Int, message: CharSequence) {
                val kind = when (code) {
                    BiometricPrompt.ERROR_USER_CANCELED,
                    BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                    BiometricPrompt.ERROR_CANCELED,
                    BiometricPrompt.ERROR_TIMEOUT -> "cancelled"
                    else -> "failed"
                }
                result.error(kind, message.toString(), null)
            }
        }
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setNegativeButtonText(cancelLabel)
            .setAllowedAuthenticators(BIOMETRIC_STRONG)
            .setConfirmationRequired(false)
            .build()
        BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), callback)
            .authenticate(info, BiometricPrompt.CryptoObject(cipher))
    }

    private fun createKey(): SecretKey {
        val spec = KeyGenParameterSpec.Builder(
            ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER)
            .apply { init(spec.build()) }
            .generateKey()
    }

    private fun keyStore() = KeyStore.getInstance(PROVIDER).apply { load(null) }

    private fun encode(bytes: ByteArray) = Base64.encodeToString(bytes, Base64.NO_WRAP)

    private fun decode(text: String) = Base64.decode(text, Base64.NO_WRAP)

    private companion object {
        const val PROVIDER = "AndroidKeyStore"
        const val ALIAS = "securevault_biometric"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val IV = "iv"
        const val BLOB = "blob"
    }
}
