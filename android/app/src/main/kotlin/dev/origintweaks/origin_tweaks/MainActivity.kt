package dev.origintweaks.origin_tweaks

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.bluetooth.BluetoothManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val store by lazy { ProfileStore(this) }
    private var pendingBluetooth: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ShizukuBridge.init(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler(::onMethodCall)
        ProfileService.sync(this)
        IslandService.sync(this)
        AutomationService.sync(this)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getShizukuState" -> result.success(ShizukuBridge.state().id)
            "requestShizuku" -> ShizukuBridge.requestPermission { result.success(it) }
            "openShizuku" -> result.success(launch(ShizukuBridge.shizukuLaunchIntent()))
            "getCurrent" -> ShizukuBridge.readCurrent { value ->
                result.success(mapOf("value" to value, "presetId" to Preset.fromValue(value)?.id))
            }
            "applyPreset" -> {
                val preset = Preset.fromId(call.argument<String>("id"))
                if (preset == null) {
                    result.error("bad_preset", "Unknown preset", null)
                } else {
                    ShizukuBridge.applyPreset(preset) { code ->
                        if (code == FrameGen.RESULT_OK) {
                            store.manualPreset = preset
                            ProfileService.sync(this)
                        }
                        result.success(code)
                    }
                }
            }
            "getManualPreset" -> result.success(store.manualPreset.id)
            "getSuperRes" -> ShizukuBridge.readSuperRes { value ->
                result.success(mapOf("level" to store.superResLevel, "value" to value))
            }
            "setSuperRes" -> ShizukuBridge.applySuperRes(call.argument<Int>("level") ?: -1) { result.success(it) }
            "getTweak" -> {
                val tweak = Tweaks.byId(call.argument<String>("id"))
                if (tweak == null) {
                    result.error("bad_tweak", "Unknown tweak", null)
                } else {
                    ShizukuBridge.readTweak(tweak) { result.success(it) }
                }
            }
            "setTweak" -> {
                val tweak = Tweaks.byId(call.argument<String>("id"))
                if (tweak == null) {
                    result.error("bad_tweak", "Unknown tweak", null)
                } else {
                    ShizukuBridge.applyTweak(tweak, call.argument<Boolean>("enabled") == true) { code ->
                        ProfileService.sync(this)
                        result.success(code)
                    }
                }
            }
            "getSetupStatus" -> result.success(ShizukuBridge.setupStatus())
            "autoSetup" -> ShizukuBridge.autoSetup { status ->
                ProfileService.sync(this)
                result.success(status)
            }
            "listApps" -> background(result) { listApps() }
            "getAppIcon" -> background(result) { appIcon(call.argument<String>("package")) }
            "getProfiles" -> result.success(store.profiles().mapValues { it.value.id })
            "setProfile" -> {
                val packageName = call.argument<String>("package")
                if (!ShellUserService.isValidPackage(packageName)) {
                    result.error("bad_package", "Invalid package name", null)
                } else {
                    store.setProfile(packageName!!, Preset.fromId(call.argument<String>("id")))
                    ProfileService.sync(this)
                    result.success(true)
                }
            }
            "isProfileServiceEnabled" -> result.success(store.profileServiceEnabled)
            "setProfileServiceEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") == true
                store.profileServiceEnabled = enabled
                if (enabled) requestNotificationPermission()
                ProfileService.sync(this)
                result.success(true)
            }
            "getIsland" -> result.success(
                IslandService.FEATURES.associateWith { store.islandEnabled(it) } +
                    ("vivo" to (Build.BRAND.contains("vivo", true) || Build.BRAND.contains("iqoo", true))),
            )
            "setIsland" -> {
                val key = call.argument<String>("key")
                if (key !in IslandService.FEATURES) return result.error("bad_key", "Unknown island feature", null)
                val enabled = call.argument<Boolean>("enabled") == true
                store.setIslandEnabled(key!!, enabled)
                if (enabled) requestNotificationPermission()
                IslandService.sync(this)
                result.success(true)
            }
            "testIsland" -> {
                requestNotificationPermission()
                IslandService.test(this, call.argument<String>("key"))
                result.success(true)
            }
            "getAutomations" -> result.success(store.automations)
            "setAutomations" -> {
                store.automations = call.argument<String>("json") ?: ""
                if (store.automations.isNotEmpty()) requestNotificationPermission()
                AutomationService.sync(this)
                result.success(true)
            }
            "bluetoothDevices" -> {
                if (checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED) {
                    result.success(bondedDevices())
                } else {
                    pendingBluetooth?.success(null)
                    pendingBluetooth = result
                    requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), BLUETOOTH_REQUEST_CODE)
                }
            }
            "wifiNetworks" -> ShizukuBridge.wifiNetworks { result.success(it) }
            "widgetAccess" -> result.success(WidgetTicker.isGranted(this))
            "grantWidgetAccess" -> ShizukuBridge.grantWidgetTicker { granted ->
                if (granted) WidgetViews.updateAll(this)
                result.success(granted)
            }
            "openWidgetAccessSettings" -> result.success(
                launch(Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                    .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, WidgetTicker.component(this).flattenToString())) ||
                    launch(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)),
            )
            "listWidgets" -> result.success(WidgetViews.placed(this))
            "widgetPreview" -> {
                val kind = call.argument<String>("kind") ?: "clock"
                val style = WidgetStyle.fromMap(call.argument<Map<String, Any?>>("style"), WidgetStyle("split"))
                val width = call.argument<Int>("width") ?: 320
                val height = call.argument<Int>("height") ?: 160
                background(result) { WidgetViews.preview(applicationContext, kind, style, width, height) }
            }
            "saveWidget" -> {
                val id = call.argument<Int>("id") ?: -1
                val provider = WidgetViews.providerOf(id, this)
                if (provider == null) {
                    result.success(false)
                } else {
                    WidgetStore.set(this, id, WidgetStyle.fromMap(call.argument<Map<String, Any?>>("style"), WidgetViews.kindOf(provider).default))
                    WidgetViews.update(this, AppWidgetManager.getInstance(this), id, provider)
                    result.success(true)
                }
            }
            "pinWidget" -> result.success(pinWidget(call.argument<String>("provider"), call.argument<Map<String, Any?>>("style")))
            "hasUsageAccess" -> result.success(ForegroundApp.hasUsageAccess(this))
            "grantUsageAccess" -> ShizukuBridge.grantUsageStats { result.success(it) }
            "openUsageAccessSettings" -> result.success(
                launch(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:$packageName"))) ||
                    launch(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)),
            )
            "getThermalStatus" -> result.success(getSystemService(PowerManager::class.java).currentThermalStatus)
            "getAppVersion" -> result.success(Updater.currentVersion(this))
            "checkUpdate" -> background(result) { with(Updater) { findUpdate(this@MainActivity)?.toMap() } }
            "installUpdate" -> installUpdate(result)
            "openReleasePage" -> result.success(
                launch(Intent(Intent.ACTION_VIEW, Uri.parse(Updater.latest?.pageUrl ?: RELEASES_PAGE))),
            )
            else -> result.notImplemented()
        }
    }

    /** Asks the launcher to place a widget; the chosen style is saved once it lands. */
    private fun pinWidget(providerName: String?, style: Map<String, Any?>?): Boolean {
        val provider = WidgetViews.KINDS.keys.firstOrNull { it.simpleName == providerName } ?: return false
        val manager = getSystemService(AppWidgetManager::class.java)
        if (!manager.isRequestPinAppWidgetSupported) return false
        val chosen = WidgetStyle.fromMap(style, WidgetViews.kindOf(provider).default)
        val callback = PendingIntent.getBroadcast(
            this, provider.name.hashCode(),
            Intent(this, WidgetPinnedReceiver::class.java)
                .putExtra(WidgetPinnedReceiver.EXTRA_PROVIDER, provider.name)
                .putExtra(WidgetPinnedReceiver.EXTRA_STYLE, chosen.encode()),
            // Mutable: the launcher adds the new widget's id to it.
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return manager.requestPinAppWidget(ComponentName(this, provider), null, callback)
    }

    private fun installUpdate(result: MethodChannel.Result) {
        val release = Updater.latest
        if (release == null) {
            result.success(Updater.INSTALL_FAILED)
            return
        }
        if (!packageManager.canRequestPackageInstalls()) {
            launch(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            result.success(Updater.INSTALL_NEEDS_PERMISSION)
            return
        }
        background(result) { Updater.install(applicationContext, release) }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        ioExecutor.execute {
            val value = runCatching(work)
            mainHandler.post {
                value.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("native_error", it.message, null) },
                )
            }
        }
    }

    private fun listApps(): List<Map<String, Any>> {
        val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packageManager.queryIntentActivities(launcherIntent, 0)
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.packageName != packageName }
            .map { info ->
                mapOf(
                    "package" to info.packageName,
                    "label" to packageManager.getApplicationLabel(info).toString(),
                    "isGame" to (info.category == ApplicationInfo.CATEGORY_GAME),
                )
            }
    }

    private fun appIcon(packageName: String?): ByteArray? {
        if (packageName == null) return null
        val drawable = packageManager.getApplicationIcon(packageName)
        val bitmap = Bitmap.createBitmap(ICON_SIZE, ICON_SIZE, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, ICON_SIZE, ICON_SIZE)
        drawable.draw(Canvas(bitmap))
        return ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    }

    /** Paired devices as {address, name}; null when Bluetooth access was refused. */
    @SuppressLint("MissingPermission")
    private fun bondedDevices(): List<Map<String, String>>? = runCatching {
        getSystemService(BluetoothManager::class.java).adapter?.bondedDevices.orEmpty()
            .map { mapOf("address" to it.address, "name" to (it.name ?: it.address)) }
            .sortedBy { it["name"] }
    }.getOrNull()

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != BLUETOOTH_REQUEST_CODE) return
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        pendingBluetooth?.success(if (granted) bondedDevices() else null)
        pendingBluetooth = null
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST_CODE)
        }
    }

    private fun launch(intent: Intent?): Boolean {
        if (intent == null) return false
        return try {
            startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: Exception) {
            false
        }
    }

    companion object {
        private const val CHANNEL = "origin_tweaks/native"
        private const val ICON_SIZE = 96
        private const val NOTIFICATION_REQUEST_CODE = 1001
        private const val BLUETOOTH_REQUEST_CODE = 1002
        private const val RELEASES_PAGE = "https://github.com/Teemo4621/origin-tweaks/releases"
    }
}
