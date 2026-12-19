package com.example.kct_vault

import android.app.KeyguardManager
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kcv/keys")
            .setMethodCallHandler { call, result ->
                if (call.method != "unlockVault") {
                    result.notImplemented()
                } else if (pending != null) {
                    result.success(false)
                } else {
                    val manager = getSystemService(KEYGUARD_SERVICE) as KeyguardManager
                    val prompt = manager.createConfirmDeviceCredentialIntent("KCT Vault", "Xác thực tài khoản")
                    if (prompt == null) result.success(false)
                    else {
                        pending = result
                        try { startActivityForResult(prompt, 4815) }
                        catch (_: Exception) { pending = null; result.success(false) }
                    }
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != 4815) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val reply = pending
        pending = null
        reply?.success(resultCode == RESULT_OK)
    }
}
