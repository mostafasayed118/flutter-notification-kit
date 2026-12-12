package com.mostafasayed.notification_kit_example

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Host implementation of the kit's OEM reliability channel.
 *
 * The kit is a pure Dart package, so host apps copy this handler (and the
 * `<queries>` block in AndroidManifest) to answer
 * `flutter_notification_kit/oem_settings`. Every attempt is guarded with
 * `resolveActivity` and recorded; a failed attempt never blocks the
 * fallthrough chain: OEM component (Samsung: official Never-sleeping-apps
 * deeplink) -> battery optimization settings -> App Info. Transsion and
 * OnePlus deliberately skip the component attempt: no reliable component
 * is published for them (see docs/internal/oem-notification-scenarios).
 *
 * `openOemSettingsDestination` answers one targeted destination at a time
 * (per-item health-screen buttons): `oemAutostart` launches only the OEM
 * component (or the Samsung deeplink), `batteryOptimization` launches the
 * battery settings list and falls back to App Info only when that page
 * cannot be opened, and `appInfo` launches App Info only.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isIgnoringBatteryOptimizations" ->
                        result.success(isIgnoringBatteryOptimizations())
                    "openReliabilitySettings" ->
                        result.success(
                            mapOf(
                                "attempts" to
                                    openReliabilitySettings(
                                        call.argument<String>("brand"),
                                    ),
                            ),
                        )
                    "openOemSettingsDestination" ->
                        result.success(
                            mapOf(
                                "attempts" to
                                    openSettingsDestination(
                                        call.argument<String>("brand"),
                                        call.argument<String>("destination"),
                                    ),
                            ),
                        )
                    else -> result.notImplemented()
                }
            }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean? {
        val powerManager =
            getSystemService(Context.POWER_SERVICE) as? PowerManager
        return powerManager?.isIgnoringBatteryOptimizations(packageName)
    }

    private fun launchAttempt(
        attempts: MutableList<Map<String, Any?>>,
        intent: Intent,
        step: String,
        target: String,
    ): Boolean {
        val resolved =
            try {
                packageManager.resolveActivity(intent, 0) != null
            } catch (error: Exception) {
                false
            }
        var launched = false
        var error: String? = null
        if (resolved) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                launched = true
            } catch (failure: ActivityNotFoundException) {
                error = failure.message
            } catch (failure: Exception) {
                error = failure.message
            }
        } else {
            error = "no activity resolved the intent"
        }
        attempts.add(
            mapOf(
                "step" to step,
                "target" to target,
                "resolved" to resolved,
                "launched" to launched,
                "error" to error,
            ),
        )
        return launched
    }

    private fun batterySettingsIntent() =
        Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)

    private fun appInfoIntent() =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.fromParts("package", packageName, null)
        }

    private fun samsungDeeplinkIntent() =
        Intent(SAMSUNG_ACTION).apply {
            setPackage(SAMSUNG_PACKAGE)
            putExtra("activity_type", 2)
        }

    private fun openReliabilitySettings(brand: String?): List<Map<String, Any?>> {
        val attempts = mutableListOf<Map<String, Any?>>()

        if (brand == "samsung") {
            if (
                launchAttempt(
                    attempts,
                    samsungDeeplinkIntent(),
                    "samsung_deeplink",
                    SAMSUNG_ACTION,
                )
            ) {
                return attempts
            }
        } else {
            val component = componentForBrand(brand)
            if (component != null) {
                val target = "${component.packageName}/${component.className}"
                if (
                    launchAttempt(
                        attempts,
                        Intent().setComponent(component),
                        "oem_component",
                        target,
                    )
                ) {
                    return attempts
                }
            }
        }

        if (
            launchAttempt(
                attempts,
                batterySettingsIntent(),
                "battery_optimization_settings",
                Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS,
            )
        ) {
            return attempts
        }

        launchAttempt(
            attempts,
            appInfoIntent(),
            "app_info",
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
        )
        return attempts
    }

    private fun openSettingsDestination(
        brand: String?,
        destination: String?,
    ): List<Map<String, Any?>> {
        val attempts = mutableListOf<Map<String, Any?>>()
        when (destination) {
            "oemAutostart" -> {
                if (brand == "samsung") {
                    launchAttempt(
                        attempts,
                        samsungDeeplinkIntent(),
                        "samsung_deeplink",
                        SAMSUNG_ACTION,
                    )
                } else {
                    val component = componentForBrand(brand)
                    if (component == null) {
                        attempts.add(
                            mapOf(
                                "step" to "oem_component",
                                "target" to "",
                                "resolved" to false,
                                "launched" to false,
                                "error" to "no component for brand",
                            ),
                        )
                    } else {
                        val target =
                            "${component.packageName}/${component.className}"
                        launchAttempt(
                            attempts,
                            Intent().setComponent(component),
                            "oem_component",
                            target,
                        )
                    }
                }
            }
            "batteryOptimization" -> {
                if (
                    !launchAttempt(
                        attempts,
                        batterySettingsIntent(),
                        "battery_optimization_settings",
                        Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS,
                    )
                ) {
                    launchAttempt(
                        attempts,
                        appInfoIntent(),
                        "app_info",
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    )
                }
            }
            else -> {
                launchAttempt(
                    attempts,
                    appInfoIntent(),
                    "app_info",
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                )
            }
        }
        return attempts
    }

    private fun componentForBrand(brand: String?): ComponentName? =
        when (brand) {
            "xiaomi" ->
                ComponentName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.autostart.AutoStartManagementActivity",
                )
            "huawei", "honor" ->
                ComponentName(
                    "com.huawei.systemmanager",
                    "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
                )
            "oppo", "realme" ->
                ComponentName(
                    "com.coloros.safecenter",
                    "com.coloros.safecenter.permission.startup.StartupAppListActivity",
                )
            "vivo" ->
                ComponentName(
                    "com.vivo.permissionmanager",
                    "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
                )
            // oneplus and transsion intentionally have no component:
            // none reliable is published for them.
            else -> null
        }

    private companion object {
        const val CHANNEL = "flutter_notification_kit/oem_settings"
        const val SAMSUNG_ACTION =
            "com.samsung.android.sm.ACTION_OPEN_CHECKABLE_LISTACTIVITY"
        const val SAMSUNG_PACKAGE = "com.samsung.android.lool"
    }
}
