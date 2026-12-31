package pl.miedza.miedza

import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Keystore encryption for the login and the fingerprint check. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miedza/ai")
            .setMethodCallHandler { call, result ->
                if (call.method == "libraries") {
                    result.success(applicationInfo.nativeLibraryDir)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miedza/widget")
            .setMethodCallHandler { call, result ->
                if (call.method == "update") {
                    MiedzaWidget.store(this, call.arguments as String)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miedza/secure")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "seal" -> result.success(seal(call.arguments as String))
                        "open" -> result.success(open(call.arguments as String))
                        "hasBiometrics" -> result.success(hasBiometrics())
                        "authenticate" -> authenticate(
                            call.argument<String>("title") ?: "",
                            call.argument<String>("cancel") ?: "",
                            result,
                        )
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("secure", e.message, null)
                }
            }
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore")
        store.load(null)
        (store.getKey(ALIAS, null) as SecretKey?)?.let { return it }
        val generator =
            KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    private fun seal(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val data = cipher.iv + cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(data, Base64.NO_WRAP)
    }

    private fun open(sealed: String): String {
        val data = Base64.decode(sealed, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, data, 0, 12))
        return String(cipher.doFinal(data, 12, data.size - 12), Charsets.UTF_8)
    }

    @Suppress("DEPRECATION")
    private fun hasBiometrics(): Boolean =
        Build.VERSION.SDK_INT >= 29 &&
            getSystemService(BiometricManager::class.java)?.canAuthenticate() ==
            BiometricManager.BIOMETRIC_SUCCESS

    private fun authenticate(title: String, cancel: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 29) {
            result.success(false)
            return
        }
        var answered = false
        fun answer(ok: Boolean) {
            if (!answered) {
                answered = true
                result.success(ok)
            }
        }
        BiometricPrompt.Builder(this)
            .setTitle(title)
            .setNegativeButton(cancel, mainExecutor) { _, _ -> answer(false) }
            .build()
            .authenticate(
                CancellationSignal(),
                mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(
                        r: BiometricPrompt.AuthenticationResult?,
                    ) = answer(true)

                    override fun onAuthenticationError(code: Int, text: CharSequence?) =
                        answer(false)
                },
            )
    }

    private companion object {
        const val ALIAS = "miedza.session"
    }
}
