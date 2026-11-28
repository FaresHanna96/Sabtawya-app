package com.sabtawya.sabtawya

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingPermissionResult: MethodChannel.Result? = null

    private val callerPermissions = arrayOf(
        Manifest.permission.READ_PHONE_STATE,
        Manifest.permission.READ_CALL_LOG,
    )

    private fun hasCallerPermissions() = callerPermissions.all {
        ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabtawya/install")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "via" -> result.success(if (installedByUpdater()) "inapp" else "link")
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabtawya/caller_id")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // The saved numbers, as {digits: name}; kept by their last
                    // ten digits so 0101…, +20101… and 0020101… all match.
                    "setNumbers" -> {
                        val map = (call.arguments as? Map<*, *>)
                            ?.entries
                            ?.associate {
                                val digits = it.key.toString().filter { c -> c.isDigit() }
                                (if (digits.length <= 10) digits else digits.takeLast(10)) to
                                    it.value.toString()
                            }
                            ?: emptyMap()
                        CallerIdStore.save(this, map)
                        result.success(null)
                    }
                    "clear" -> {
                        CallerIdStore.clear(this)
                        result.success(null)
                    }
                    "hasPermissions" -> result.success(hasCallerPermissions())
                    // «الظهور فوق التطبيقات», for the name on the screen.
                    "canShowOnScreen" -> result.success(CallerOverlay.allowed(this))
                    "openOverlaySettings" -> {
                        openOverlaySettings()
                        result.success(null)
                    }
                    // Small remembered choices: "user_off" (the servant turned
                    // it off themselves), "prompted" (we already asked).
                    "getFlag" -> result.success(
                        CallerIdStore.flag(this, call.arguments.toString()),
                    )
                    "setFlag" -> {
                        val args = call.arguments as? Map<*, *>
                        CallerIdStore.setFlag(
                            this,
                            args?.get("name").toString(),
                            args?.get("value") == true,
                        )
                        result.success(null)
                    }
                    "isEnabled" ->
                        result.success(CallerIdStore.isEnabled(this) && hasCallerPermissions())
                    "requestPermissions" -> {
                        if (hasCallerPermissions()) {
                            result.success(true)
                        } else {
                            pendingPermissionResult?.success(false)
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(this, callerPermissions, 4701)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// Whether the running version came from the in-app updater: the APK it
    /// downloaded (it stays in the app's storage) is this very version.
    private fun installedByUpdater(): Boolean = try {
        val apk = File(filesDir, "ota_update/sabtawya-update.apk")
        val downloaded =
            if (apk.exists()) packageManager.getPackageArchiveInfo(apk.path, 0) else null
        downloaded != null &&
            PackageInfoCompat.getLongVersionCode(downloaded) ==
            PackageInfoCompat.getLongVersionCode(
                packageManager.getPackageInfo(packageName, 0),
            )
    } catch (e: Exception) {
        false
    }

    /// This app's page of «الظهور فوق التطبيقات», or the whole list where the
    /// phone has no per-app page.
    private fun openOverlaySettings() {
        val action = Settings.ACTION_MANAGE_OVERLAY_PERMISSION
        try {
            startActivity(Intent(action, Uri.parse("package:$packageName")))
        } catch (e: Exception) {
            try {
                startActivity(Intent(action))
            } catch (ignored: Exception) {
                // No such page on this phone.
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4701) {
            pendingPermissionResult?.success(hasCallerPermissions())
            pendingPermissionResult = null
        }
    }
}
