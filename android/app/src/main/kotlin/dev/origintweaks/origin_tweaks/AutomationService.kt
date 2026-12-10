package dev.origintweaks.origin_tweaks

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.UiModeManager
import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.input.InputManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import android.view.InputDevice
import android.view.KeyEvent
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.concurrent.Executors
import kotlin.math.roundToInt

/** One saved rule, parsed from the JSON the Flutter Automation tab writes. */
data class AutoRule(
    val id: String,
    val trigger: String,
    /** True for "when it disconnects / closes / unplugs". */
    val off: Boolean = false,
    /** App package, Bluetooth address or Wi-Fi SSID, depending on [trigger]; null matches any. */
    val target: String? = null,
    /** Minute of day for the time trigger, percent for the battery trigger. */
    val number: Int? = null,
    /** Weekdays the rule may run on, bit 0 = Monday. */
    val days: Int = ALL_DAYS,
    val from: Int? = null,
    val to: Int? = null,
    val onlyCharging: Boolean = false,
    val revert: Boolean = false,
    val actions: List<AutoStep> = emptyList(),
) {
    data class AutoStep(val kind: String, val packageName: String? = null, val on: Boolean = true, val value: Int? = null)

    /** The "only when" conditions; [weekday] 0 = Monday, [minute] of the day. */
    fun allows(weekday: Int, minute: Int, charging: Boolean): Boolean {
        if (days and (1 shl weekday) == 0) return false
        if (onlyCharging && !charging) return false
        val start = from ?: return true
        val end = to ?: return true
        return if (start <= end) minute in start until end else minute >= start || minute < end
    }

    companion object {
        const val ALL_DAYS = 0x7F

        /** Enabled rules only; broken entries are skipped. */
        fun parse(json: String): List<AutoRule> = runCatching {
            val list = JSONArray(json)
            (0 until list.length()).mapNotNull { i -> list.optJSONObject(i)?.let(::fromJson) }
        }.getOrDefault(emptyList())

        private fun fromJson(o: JSONObject): AutoRule? {
            if (!o.optBoolean("enabled", true)) return null
            val steps = o.optJSONArray("actions") ?: JSONArray()
            val rule = AutoRule(
                id = o.optString("id"),
                trigger = o.optString("trigger"),
                off = o.optBoolean("off", false),
                target = (o.optString("triggerPackage").ifEmpty { null }) ?: o.optString("triggerValue").ifEmpty { null },
                number = o.optInt("number", -1).takeIf { it >= 0 },
                days = o.optInt("days", ALL_DAYS),
                from = o.optInt("onlyFrom", -1).takeIf { it >= 0 },
                to = o.optInt("onlyTo", -1).takeIf { it >= 0 },
                onlyCharging = o.optBoolean("onlyCharging", false),
                revert = o.optBoolean("revert", false),
                actions = (0 until steps.length()).mapNotNull { j ->
                    val s = steps.optJSONObject(j) ?: return@mapNotNull null
                    AutoStep(
                        kind = s.optString("kind"),
                        packageName = s.optString("package").ifEmpty { null },
                        on = s.optBoolean("on", true),
                        value = s.optInt("value", -1).takeIf { it >= 0 },
                    )
                },
            )
            return rule.takeIf { it.actions.isNotEmpty() }
        }
    }
}

/**
 * Runs the Automation tab's rules. Most of its events can't be received from the manifest on
 * API 26+, so this is a foreground service that lives while any rule is on.
 */
class AutomationService : Service() {
    private val handler = Handler(Looper.getMainLooper())

    // Steps run in order on one worker, so a "wait" step delays only the steps after it.
    private val worker = Executors.newSingleThreadExecutor()
    private lateinit var store: ProfileStore
    private lateinit var audio: AudioManager
    private lateinit var input: InputManager
    private lateinit var connectivity: ConnectivityManager
    private lateinit var camera: CameraManager
    private var rules: List<AutoRule> = emptyList()
    private var audioReady = false
    private var foreground: String? = null
    private var batteryLevel = -1
    private var charging = false
    private var torchOn = false
    private var wifiSsid: String? = null
    private var lastMinute = -1
    private val gamepads = HashSet<Int>()

    /** Undo steps for rules that revert, keyed by rule id; filled when the rule starts. */
    private val undo = HashMap<String, MutableList<() -> Unit>>()

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_POWER_CONNECTED -> start(CHARGER)
                Intent.ACTION_POWER_DISCONNECTED -> end(CHARGER)
                Intent.ACTION_USER_PRESENT -> start(UNLOCK)
                Intent.ACTION_BATTERY_CHANGED -> onBattery(intent)
                BluetoothDevice.ACTION_ACL_CONNECTED -> address(intent)?.let { start(BLUETOOTH, it) }
                BluetoothDevice.ACTION_ACL_DISCONNECTED -> address(intent)?.let { end(BLUETOOTH, it) }
            }
        }

        @Suppress("DEPRECATION")
        private fun address(intent: Intent) = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)?.address
    }

    private val audioCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) {
            // The first call lists devices already connected at registration; not news.
            if (!audioReady) {
                audioReady = true
                return
            }
            if (added.any { it.isSink && it.type in HEADPHONE_TYPES }) start(HEADPHONES)
        }

        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) {
            if (removed.any { it.isSink && it.type in HEADPHONE_TYPES }) end(HEADPHONES)
        }
    }

    private val inputListener = object : InputManager.InputDeviceListener {
        override fun onInputDeviceAdded(deviceId: Int) {
            val device = InputDevice.getDevice(deviceId) ?: return
            if (device.isVirtual || !device.isGamepad()) return
            if (gamepads.add(deviceId) && gamepads.size == 1) start(GAMEPAD)
        }

        // The device is already gone here, so only ids seen as gamepads count.
        override fun onInputDeviceRemoved(deviceId: Int) {
            if (gamepads.remove(deviceId) && gamepads.isEmpty()) end(GAMEPAD)
        }

        override fun onInputDeviceChanged(deviceId: Int) = Unit
    }

    private val wifiCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            worker.execute {
                val ssid = ShizukuBridge.blocking<String?>(null) { it.wifiSsid() } ?: return@execute
                handler.post {
                    wifiSsid = ssid
                    start(WIFI, ssid)
                }
            }
        }

        override fun onLost(network: Network) {
            handler.post {
                val ssid = wifiSsid ?: return@post
                wifiSsid = null
                end(WIFI, ssid)
            }
        }
    }

    private val torchCallback = object : CameraManager.TorchCallback() {
        override fun onTorchModeChanged(cameraId: String, enabled: Boolean) {
            torchOn = enabled
        }
    }

    // shortcut: polls usage events every 2 s like ProfileService; an accessibility service would be instant.
    private val pollForeground = object : Runnable {
        override fun run() {
            val now = ForegroundApp.current(this@AutomationService)
            val previous = foreground
            if (now != null && now != previous) {
                foreground = now
                previous?.let { end(APP, it) }
                start(APP, now)
            }
            handler.postDelayed(this, POLL_MS)
        }
    }

    // shortcut: a 20 s tick can fire up to 20 s late and pauses in deep doze; exact alarms would be on time.
    private val clock = object : Runnable {
        override fun run() {
            val minute = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }
            if (minute != lastMinute) {
                lastMinute = minute
                rules.filter { it.trigger == TIME && it.number == minute }.forEach(::launch)
            }
            handler.postDelayed(this, CLOCK_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ShizukuBridge.init(applicationContext)
        store = ProfileStore(this)
        audio = getSystemService(AudioManager::class.java)
        input = getSystemService(InputManager::class.java)
        connectivity = getSystemService(ConnectivityManager::class.java)
        camera = getSystemService(CameraManager::class.java)
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, getString(R.string.automation_channel), NotificationManager.IMPORTANCE_MIN)
                .apply { setShowBadge(false) },
        )
        startForeground(
            NOTIFICATION_ID,
            Notification.Builder(this, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_tile_on)
                .setContentTitle(getString(R.string.automation_running))
                .setOngoing(true)
                .setContentIntent(
                    PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE),
                )
                .build(),
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
        )
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_POWER_CONNECTED)
            addAction(Intent.ACTION_POWER_DISCONNECTED)
            addAction(Intent.ACTION_USER_PRESENT)
            addAction(Intent.ACTION_BATTERY_CHANGED)
            addAction(BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
        }
        registerReceiver(receiver, filter)
        audio.registerAudioDeviceCallback(audioCallback, handler)
        input.registerInputDeviceListener(inputListener, handler)
        input.inputDeviceIds.forEach { id -> InputDevice.getDevice(id)?.takeIf { !it.isVirtual && it.isGamepad() }?.let { gamepads.add(id) } }
        camera.registerTorchCallback(torchCallback, handler)
        connectivity.registerNetworkCallback(
            NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build(),
            wifiCallback,
            handler,
        )
        reload()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        reload()
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        runCatching { unregisterReceiver(receiver) }
        audio.unregisterAudioDeviceCallback(audioCallback)
        input.unregisterInputDeviceListener(inputListener)
        camera.unregisterTorchCallback(torchCallback)
        runCatching { connectivity.unregisterNetworkCallback(wifiCallback) }
        worker.shutdown()
        super.onDestroy()
    }

    private fun reload() {
        rules = AutoRule.parse(store.automations)
        undo.keys.retainAll(rules.map { it.id }.toSet())
        handler.removeCallbacks(pollForeground)
        handler.removeCallbacks(clock)
        if (rules.any { it.trigger == APP }) {
            foreground = ForegroundApp.current(this)
            handler.postDelayed(pollForeground, POLL_MS)
        }
        if (rules.any { it.trigger == TIME }) handler.post(clock)
    }

    private fun onBattery(intent: Intent) {
        val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, 100)
        charging = intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0
        if (level < 0 || scale <= 0) return
        val percent = level * 100 / scale
        val previous = batteryLevel
        batteryLevel = percent
        if (previous < 0) return
        // Fires once when the level drops to or below the threshold, not on every change after.
        rules.filter { it.trigger == BATTERY && it.number != null && previous > it.number && percent <= it.number }
            .forEach(::launch)
    }

    /** Something connected, opened or started: [target] is the package, address or SSID it concerns. */
    private fun start(trigger: String, target: String? = null) {
        Log.i(TAG, "start $trigger ${target.orEmpty()}")
        rules.filter { it.trigger == trigger && !it.off && it.matches(target) }.forEach(::launch)
    }

    /** The opposite edge: rules waiting for it run, and rules that changed things undo them. */
    private fun end(trigger: String, target: String? = null) {
        Log.i(TAG, "end $trigger ${target.orEmpty()}")
        val matching = rules.filter { it.trigger == trigger && it.matches(target) }
        matching.filter { it.revert && !it.off }.forEach { rule ->
            val steps = undo.remove(rule.id) ?: return@forEach
            worker.execute { steps.asReversed().forEach { runCatching(it) } }
        }
        matching.filter { it.off }.forEach(::launch)
    }

    private fun AutoRule.matches(value: String?) = target == null || target == value

    private fun launch(rule: AutoRule) {
        val now = Calendar.getInstance()
        val weekday = (now.get(Calendar.DAY_OF_WEEK) + 5) % 7
        val minute = now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE)
        if (!rule.allows(weekday, minute, charging)) return
        val steps = if (rule.revert && !rule.off) mutableListOf<() -> Unit>().also { undo[rule.id] = it } else null
        worker.execute { rule.actions.forEach { step -> runCatching { perform(step, steps) }.onFailure { Log.w(TAG, "${step.kind} failed", it) } } }
    }

    /** Runs one step on the worker; when [undo] is given, first records how to put things back. */
    private fun perform(step: AutoRule.AutoStep, undo: MutableList<() -> Unit>?) {
        val on = step.on
        val value = step.value
        when (step.kind) {
            OPEN_APP -> step.packageName?.let { handler.post { openApp(it) } }
            CLOSE_APP -> step.packageName?.let { pkg -> ShizukuBridge.blocking(false) { it.forceStop(pkg) } }
            WAIT -> SystemClock.sleep((value ?: 0).coerceAtMost(MAX_WAIT_S) * 1000L)
            MEDIA -> mediaKey(MEDIA_KEYS.getOrElse(value ?: 0) { KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE })
            ROTATION -> {
                undo?.add(systemSetting(Settings.System.ACCELEROMETER_ROTATION))
                Settings.System.putInt(contentResolver, Settings.System.ACCELEROMETER_ROTATION, if (on) 1 else 0)
            }
            SCREEN_TIMEOUT -> if (value != null) {
                undo?.add(systemSetting(Settings.System.SCREEN_OFF_TIMEOUT))
                Settings.System.putInt(contentResolver, Settings.System.SCREEN_OFF_TIMEOUT, value * 1000)
            }
            BRIGHTNESS -> if (value != null) {
                if (undo != null) {
                    val before = ShizukuBridge.blocking(-1) { it.brightness }
                    val restoreMode = systemSetting(Settings.System.SCREEN_BRIGHTNESS_MODE)
                    undo.add {
                        if (before >= 0) ShizukuBridge.blocking(false) { it.setBrightness(before) }
                        restoreMode()
                    }
                }
                // Auto-brightness would move the slider straight back.
                Settings.System.putInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS_MODE, 0)
                ShizukuBridge.blocking(false) { it.setBrightness(value.coerceIn(0, 100)) }
            }
            MEDIA_VOLUME, RING_VOLUME -> if (value != null) {
                val stream = if (step.kind == MEDIA_VOLUME) AudioManager.STREAM_MUSIC else AudioManager.STREAM_RING
                val before = audio.getStreamVolume(stream)
                undo?.add { setVolume(stream, before) }
                setVolume(stream, (audio.getStreamMaxVolume(stream) * value.coerceIn(0, 100) / 100f).roundToInt())
            }
            RINGER -> if (value != null) {
                val before = audio.ringerMode
                undo?.add { audio.ringerMode = before }
                audio.ringerMode = value.coerceIn(AudioManager.RINGER_MODE_SILENT, AudioManager.RINGER_MODE_NORMAL)
            }
            FLASHLIGHT -> {
                val before = torchOn
                undo?.add { setTorch(before) }
                setTorch(on)
            }
            FPS -> {
                val preset = Preset.entries.firstOrNull { it.targetFps == (value ?: 0) } ?: Preset.OFF
                if (undo != null) {
                    val before = Preset.fromValue(FrameGen.readInterpolation(this)) ?: Preset.OFF
                    undo.add { applyPreset(before) }
                }
                applyPreset(preset)
            }
            in SWITCHES -> {
                if (undo != null) {
                    val before = switchState(step.kind)
                    if (before != null) undo.add { ShizukuBridge.blocking(false) { it.setSwitch(step.kind, before) } }
                }
                ShizukuBridge.blocking(false) { it.setSwitch(step.kind, on) }
            }
        }
    }

    /** Current state of a shell switch, read without the shell. */
    private fun switchState(kind: String): Boolean? = when (kind) {
        WIFI_SWITCH -> getSystemService(WifiManager::class.java).isWifiEnabled
        BLUETOOTH_SWITCH -> Settings.Global.getInt(contentResolver, "bluetooth_on", 0) != 0
        DATA -> Settings.Global.getInt(contentResolver, "mobile_data", 0) != 0
        AIRPLANE -> Settings.Global.getInt(contentResolver, Settings.Global.AIRPLANE_MODE_ON, 0) != 0
        DARK_MODE -> getSystemService(UiModeManager::class.java).nightMode == UiModeManager.MODE_NIGHT_YES
        BATTERY_SAVER -> getSystemService(PowerManager::class.java).isPowerSaveMode
        DND -> getSystemService(NotificationManager::class.java).currentInterruptionFilter !=
            NotificationManager.INTERRUPTION_FILTER_ALL
        else -> null
    }

    // WRITE_SECURE_SETTINGS (granted in setup) also lets the app write system settings.
    private fun systemSetting(name: String): () -> Unit {
        val before = Settings.System.getInt(contentResolver, name, -1)
        return { if (before >= 0) Settings.System.putInt(contentResolver, name, before) }
    }

    private fun applyPreset(preset: Preset) {
        if (FrameGen.apply(this, preset) == FrameGen.RESULT_OK) {
            store.manualPreset = preset
            handler.post { ProfileService.sync(this) }
        }
    }

    // OriginOS ignores a volume of 0 from apps; the shell may still set it.
    private fun setVolume(stream: Int, index: Int) {
        audio.setStreamVolume(stream, index, 0)
        if (audio.getStreamVolume(stream) != index) ShizukuBridge.blocking(false) { it.setVolume(stream, index) }
    }

    private fun setTorch(on: Boolean) {
        val id = camera.cameraIdList.firstOrNull {
            camera.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        } ?: return
        camera.setTorchMode(id, on)
    }

    private fun mediaKey(code: Int) {
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    private fun openApp(packageName: String) {
        val launch = packageManager.getLaunchIntentForPackage(packageName)?.component ?: return
        // Android blocks activity starts from the background; the shell is allowed to.
        ShizukuBridge.startActivity(launch.flattenToString()) { ok ->
            if (!ok) runCatching { startActivity(Intent().setComponent(launch).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }

    companion object {
        private const val TAG = "OriginAutomation"
        private const val CHANNEL_ID = "automation"
        private const val NOTIFICATION_ID = 31
        private const val POLL_MS = 2_000L
        private const val CLOCK_MS = 20_000L
        private const val MAX_WAIT_S = 600

        // Triggers
        const val HEADPHONES = "headphones"
        const val GAMEPAD = "gamepad"
        const val CHARGER = "charger"
        const val APP = "app"
        const val BLUETOOTH = "bluetooth"
        const val WIFI = "wifi"
        const val TIME = "time"
        const val BATTERY = "battery"
        const val UNLOCK = "unlock"

        // Actions
        const val OPEN_APP = "openApp"
        const val CLOSE_APP = "closeApp"
        const val ROTATION = "rotation"
        const val DND = "dnd"
        const val WIFI_SWITCH = "wifi"
        const val BLUETOOTH_SWITCH = "bluetooth"
        const val DATA = "data"
        const val AIRPLANE = "airplane"
        const val DARK_MODE = "darkMode"
        const val BATTERY_SAVER = "batterySaver"
        const val FLASHLIGHT = "flashlight"
        const val BRIGHTNESS = "brightness"
        const val MEDIA_VOLUME = "mediaVolume"
        const val RING_VOLUME = "ringVolume"
        const val RINGER = "ringer"
        const val SCREEN_TIMEOUT = "screenTimeout"
        const val FPS = "fps"
        const val MEDIA = "media"
        const val WAIT = "wait"

        private val SWITCHES = ShellUserService.SWITCHES.keys
        private val MEDIA_KEYS = listOf(
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_MEDIA_NEXT, KeyEvent.KEYCODE_MEDIA_PREVIOUS,
        )

        private val HEADPHONE_TYPES = setOf(
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_USB_HEADSET,
        )

        private fun InputDevice.isGamepad(): Boolean =
            supportsSource(InputDevice.SOURCE_GAMEPAD) || supportsSource(InputDevice.SOURCE_JOYSTICK)

        fun sync(context: Context) {
            val intent = Intent(context, AutomationService::class.java)
            if (AutoRule.parse(ProfileStore(context).automations).isNotEmpty()) {
                try { context.startForegroundService(intent) } catch (e: Exception) { Log.w(TAG, "cannot start", e) }
            } else {
                context.stopService(intent)
            }
        }
    }
}
