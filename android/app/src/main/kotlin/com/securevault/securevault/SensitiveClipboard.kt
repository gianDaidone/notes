package com.securevault.securevault

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle

/** Copia un testo senza mostrarlo in anteprima e lo rimuove dopo un po'. */
class SensitiveClipboard(context: Context) {
    private val manager = context.getSystemService(ClipboardManager::class.java)
    private val handler = Handler(Looper.getMainLooper())

    fun copy(text: String, clearAfterMs: Long) {
        val clip = ClipData.newPlainText(LABEL, text)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            clip.description.extras = PersistableBundle().apply {
                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
            }
        }
        manager.setPrimaryClip(clip)
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed(::clear, clearAfterMs)
    }

    private fun clear() {
        // In background il sistema non lascia leggere gli appunti (null): nel
        // dubbio si svuotano, per non lasciarvi la password.
        val label = manager.primaryClipDescription?.label
        if (label != null && label != LABEL) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            manager.clearPrimaryClip()
        } else {
            manager.setPrimaryClip(ClipData.newPlainText("", ""))
        }
    }

    private companion object {
        const val LABEL = "SecureVault"
    }
}
