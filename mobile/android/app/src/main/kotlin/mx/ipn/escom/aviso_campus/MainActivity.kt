package mx.ipn.escom.aviso_campus

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val sessionAlias = "mx.ipn.escom.aviso_campus.session"
    private val sessionFile by lazy { AtomicFile(File(noBackupFilesDir, "hosted-session")) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mx.ipn.escom.aviso_campus/session")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "read" -> result.success(readSession())
                        "write" -> {
                            writeSession(requireNotNull(call.arguments as? String))
                            result.success(null)
                        }
                        "clear" -> {
                            sessionFile.delete()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("session_storage", "No se pudo acceder a la sesión segura.", null)
                }
            }
    }

    private fun sessionKey(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(sessionAlias, null) as? SecretKey)?.let { return it }
        val specification = KeyGenParameterSpec.Builder(
            sessionAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            .apply { init(specification) }
            .generateKey()
    }

    private fun readSession(): String? {
        if (!sessionFile.baseFile.exists()) return null
        val stored = sessionFile.readFully()
        val ivSize = stored[0].toInt() and 0xff
        val iv = stored.copyOfRange(1, ivSize + 1)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, sessionKey(), GCMParameterSpec(128, iv))
        return cipher.doFinal(stored.copyOfRange(ivSize + 1, stored.size)).toString(Charsets.UTF_8)
    }

    private fun writeSession(value: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, sessionKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val stream = sessionFile.startWrite()
        try {
            stream.write(cipher.iv.size)
            stream.write(cipher.iv)
            stream.write(encrypted)
            sessionFile.finishWrite(stream)
        } catch (error: Exception) {
            sessionFile.failWrite(stream)
            throw error
        }
    }
}
