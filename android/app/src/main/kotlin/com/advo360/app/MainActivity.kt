package com.advo360.app

import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The Maps key and this build's identity, for Places calls over HTTP:
        // a key restricted to the app is refused without them.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "advo360/maps").setMethodCallHandler { call, result ->
            if (call.method == "config") {
                result.success(mapOf("key" to mapsKey(), "app" to packageName, "cert" to signingSha1()))
            } else {
                result.notImplemented()
            }
        }
    }

    private fun mapsKey(): String? =
        packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA).metaData?.getString("com.google.android.geo.API_KEY")

    /** SHA-1 of the certificate this build is signed with, as hex. */
    @Suppress("DEPRECATION")
    private fun signingSha1(): String? {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES).signingInfo?.apkContentsSigners
        } else {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES).signatures
        }
        val cert = signatures?.firstOrNull() ?: return null
        return MessageDigest.getInstance("SHA-1").digest(cert.toByteArray()).joinToString("") { "%02X".format(it) }
    }
}
