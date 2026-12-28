package com.securevault.securevault

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.withResumed
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import kotlin.concurrent.thread
import kotlinx.coroutines.launch

/**
 * Scarica un aggiornamento direttamente nella sessione dell'installatore di
 * sistema, senza salvare l'APK. Prima di installarlo Android controlla che la
 * firma sia la stessa dell'app presente e chiede conferma all'utente.
 */
class AppUpdater(private val activity: FragmentActivity, private val channel: MethodChannel) {
    private val installer = activity.packageManager.packageInstaller
    private var running = false

    fun version(): String =
        activity.packageManager.getPackageInfo(activity.packageName, 0).versionName ?: ""

    /** Dalla versione 8 Android vuole un consenso per ogni app che ne installa altre. */
    fun canInstall(): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
        activity.packageManager.canRequestPackageInstalls()

    fun openInstallSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        activity.startActivity(
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}"),
            ),
        )
    }

    /**
     * Restituisce false se l'utente annulla. Se va a buon fine Android chiude
     * l'app per sostituirla, quindi non arriva nessuna risposta.
     */
    fun install(url: String, sha256: String, size: Long, result: MethodChannel.Result) {
        if (running) return result.error("busy", null, null)
        running = true
        thread {
            var sessionId = -1
            try {
                sessionId = installer.createSession(
                    PackageInstaller.SessionParams(
                        PackageInstaller.SessionParams.MODE_FULL_INSTALL,
                    ).apply {
                        setAppPackageName(activity.packageName)
                        setSize(size)
                    },
                )
                installer.openSession(sessionId).use { session ->
                    download(session, url, sha256, size)
                    session.commit(statusSender(sessionId, result))
                }
            } catch (e: Exception) {
                if (sessionId != -1) runCatching { installer.abandonSession(sessionId) }
                val code = if (e is IOException) "network" else "failed"
                finish { result.error(code, e.message, null) }
            }
        }
    }

    private fun download(
        session: PackageInstaller.Session,
        url: String,
        sha256: String,
        size: Long,
    ) {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = TIMEOUT_MS
        connection.readTimeout = TIMEOUT_MS
        connection.setRequestProperty("User-Agent", "SecureVault")
        try {
            if (connection.responseCode != HttpURLConnection.HTTP_OK) {
                throw IOException("HTTP ${connection.responseCode}")
            }
            val digest = MessageDigest.getInstance("SHA-256")
            var done = 0L
            var shown = -1
            connection.inputStream.use { input ->
                session.openWrite("app", 0, size).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        done += read
                        if (done > size) throw IOException("File più grande del previsto")
                        digest.update(buffer, 0, read)
                        output.write(buffer, 0, read)
                        val percent = (done * 100 / size).toInt()
                        if (percent != shown) {
                            shown = percent
                            activity.runOnUiThread { channel.invokeMethod("progress", percent) }
                        }
                    }
                    session.fsync(output)
                }
            }
            val actual = digest.digest().joinToString("") { "%02x".format(it) }
            if (done != size || actual != sha256) throw IOException("File incompleto o alterato")
        } finally {
            connection.disconnect()
        }
    }

    /** Riceve l'esito della sessione e apre la richiesta di conferma. */
    private fun statusSender(sessionId: Int, result: MethodChannel.Result) = run {
        val action = "${activity.packageName}.UPDATE_STATUS"
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != sessionId) return
                val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)
                if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                    IntentCompat.getParcelableExtra(intent, Intent.EXTRA_INTENT, Intent::class.java)
                        ?.let(::askUser)
                    return
                }
                activity.applicationContext.unregisterReceiver(this)
                finish {
                    when (status) {
                        PackageInstaller.STATUS_SUCCESS -> result.success(true)
                        PackageInstaller.STATUS_FAILURE_ABORTED -> result.success(false)
                        else -> result.error(
                            "failed",
                            intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE),
                            null,
                        )
                    }
                }
            }
        }
        ContextCompat.registerReceiver(
            activity.applicationContext,
            receiver,
            IntentFilter(action),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        // Modificabile perché il sistema vi aggiunge l'esito.
        val mutable =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        PendingIntent.getBroadcast(
            activity,
            sessionId,
            Intent(action).setPackage(activity.packageName),
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        ).intentSender
    }

    /** Android non mostra la conferma se l'app è in background: si aspetta il ritorno. */
    private fun askUser(confirmation: Intent) {
        activity.lifecycleScope.launch {
            activity.lifecycle.withResumed { activity.startActivity(confirmation) }
        }
    }

    private fun finish(reply: () -> Unit) = activity.runOnUiThread {
        running = false
        reply()
    }

    private companion object {
        const val TIMEOUT_MS = 20_000
    }
}
