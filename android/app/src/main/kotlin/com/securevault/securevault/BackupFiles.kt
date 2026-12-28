package com.securevault.securevault

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

/**
 * Salva e apre i file di backup con il selettore di sistema, che non richiede
 * permessi. EXTRA_LOCAL_ONLY nasconde i servizi cloud.
 *
 * Va creato insieme all'activity: i launcher si registrano prima dell'avvio.
 */
class BackupFiles(private val activity: FragmentActivity) {
    private var pending: MethodChannel.Result? = null
    private var content = ByteArray(0)

    private val creator = activity.registerForActivityResult(
        object : ActivityResultContracts.CreateDocument("application/octet-stream") {
            override fun createIntent(context: Context, input: String) =
                super.createIntent(context, input).putExtra(Intent.EXTRA_LOCAL_ONLY, true)
        },
    ) { uri -> finish(uri, false) { write(it) } }

    private val opener = activity.registerForActivityResult(
        object : ActivityResultContracts.OpenDocument() {
            override fun createIntent(context: Context, input: Array<String>) =
                super.createIntent(context, input).putExtra(Intent.EXTRA_LOCAL_ONLY, true)
        },
    ) { uri -> finish(uri, null) { read(it) } }

    /** Restituisce true se il file è stato salvato, false se annullato. */
    fun save(name: String, text: String, result: MethodChannel.Result) = start(result) {
        content = text.toByteArray()
        creator.launch(name)
    }

    /** Restituisce il testo del file, o null se annullato. */
    fun open(result: MethodChannel.Result) = start(result) { opener.launch(arrayOf("*/*")) }

    private fun start(result: MethodChannel.Result, launch: () -> Unit) {
        if (pending != null) return result.error("busy", null, null)
        pending = result
        try {
            launch()
        } catch (e: RuntimeException) { // nessun selettore di file sul dispositivo
            pending = null
            result.error("unavailable", e.message, null)
        }
    }

    private fun finish(uri: Uri?, cancelled: Any?, work: (Uri) -> Any) {
        val result = pending ?: return
        pending = null
        if (uri == null) {
            content = ByteArray(0)
            return result.success(cancelled)
        }
        thread {
            val outcome = runCatching { work(uri) }
            activity.runOnUiThread {
                outcome.fold(result::success) { result.error("io", it.message, null) }
            }
        }
    }

    private fun write(uri: Uri): Boolean {
        val bytes = content
        content = ByteArray(0)
        try {
            activity.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
            // Un backup incompleto si scoprirebbe solo quando serve.
            if (!readBytes(uri).contentEquals(bytes)) throw IOException("File incompleto")
        } catch (e: Exception) {
            runCatching { DocumentsContract.deleteDocument(activity.contentResolver, uri) }
            throw e
        }
        return true
    }

    private fun read(uri: Uri): String = readBytes(uri).toString(Charsets.UTF_8)

    private fun readBytes(uri: Uri): ByteArray {
        val size = activity.contentResolver.openAssetFileDescriptor(uri, "r")!!.use { it.length }
        if (size > MAX_BYTES) throw IOException("File troppo grande")
        return activity.contentResolver.openInputStream(uri)!!.use { it.readBytes() }
    }

    private companion object {
        const val MAX_BYTES = 64L * 1024 * 1024
    }
}
