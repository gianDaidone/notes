package com.securevault.securevault

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// BiometricPrompt richiede una FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    private val backups = BackupFiles(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        // Blocca screenshot, registrazione schermo e anteprima nelle app recenti.
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val vault = BiometricVault(this)
        MethodChannel(messenger, "securevault/biometrics").setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> result.success(vault.isAvailable())
                "isEnabled" -> result.success(vault.isEnabled())
                "save" -> vault.save(call.arguments as String, result)
                "read" -> vault.read(result)
                "clear" -> {
                    vault.clear()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "securevault/backup").setMethodCallHandler { call, result ->
            when (call.method) {
                "save" -> backups.save(
                    call.argument<String>("name")!!,
                    call.argument<String>("text")!!,
                    result,
                )
                "open" -> backups.open(result)
                else -> result.notImplemented()
            }
        }

        val updates = MethodChannel(messenger, "securevault/updater")
        val updater = AppUpdater(this, updates)
        updates.setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> result.success(updater.version())
                "canInstall" -> result.success(updater.canInstall())
                "openInstallSettings" -> {
                    updater.openInstallSettings()
                    result.success(null)
                }
                "install" -> updater.install(
                    call.argument<String>("url")!!,
                    call.argument<String>("sha256")!!,
                    call.argument<Number>("size")!!.toLong(),
                    result,
                )
                else -> result.notImplemented()
            }
        }

        val clipboard = SensitiveClipboard(applicationContext)
        MethodChannel(messenger, "securevault/clipboard").setMethodCallHandler { call, result ->
            when (call.method) {
                "copy" -> {
                    clipboard.copy(
                        call.argument<String>("text")!!,
                        call.argument<Int>("clearAfterMs")!!.toLong(),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
