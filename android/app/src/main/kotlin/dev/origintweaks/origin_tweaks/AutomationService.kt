package dev.origintweaks.origin_tweaks

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.hardware.input.InputManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.InputDevice
import org.json.JSONArray

/** One saved rule, parsed from the JSON the Flutter Automation tab writes. */
data class AutoRule(val trigger: String, val triggerPackage: String?, val actions: List<AutoStep>) {
    data class AutoStep(val kind: String, val packageName: String?, val on: Boolean)

    companion object {
        /** Enabled rules only; broken entries are skipped. */
        fun parse(json: String): List<AutoRule> = runCatching {
            val list = JSONArray(json)
            (0 until list.length()).mapNotNull { i ->
                val o = list.optJSONObject(i) ?: return@mapNotNull null
                if (!o.optBoolean("enabled", true)) return@mapNotNull null
                val steps = o.optJSONArray("actions") ?: JSONArray()
                AutoRule(
                    trigger = o.optString("trigger"),
                    triggerPackage = o.optString("triggerPackage").ifEmpty { null },
                    actions = (0 until steps.length()).mapNotNull { j ->
                        val s = steps.optJSONObject(j) ?: return@mapNotNull null
                        AutoStep(s.optString("kind"), s.optString("package").ifEmpty { null }, s.optBoolean("on", true))
                    },
                )
            }.filter { it.actions.isNotEmpty() }
        }.getOrDefault(emptyList())
    }
}

/**
 * Runs the Automation tab's rules. Charger, headphone and controller events can't be received
 * from the manifest on API 26+, so this is a foreground service that lives while any rule is on.
 */
class AutomationService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var store: ProfileStore
    private lateinit var audio: AudioManager
    private lateinit var input: InputManager
    private var rules: List<AutoRule> = emptyList()
    private var audioReady = false
    private var foreground: String? = null

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_POWER_CONNECTED) fire(CHARGER)
        }
    }

    private val audioCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) {
            // The first call lists devices already connected at registration; not news.
            if (!audioReady) {
                audioReady = true
                return
            }
            if (added.any { it.isSink && it.type in BT_HEADPHONES }) fire(HEADPHONES)
        }
    }

    private val inputListener = object : InputManager.InputDeviceListener {
        override fun onInputDeviceAdded(deviceId: Int) {
            val device = InputDevice.getDevice(deviceId) ?: return
            if (!device.isVirtual && device.isGamepad()) fire(GAMEPAD)
        }

        override fun onInputDeviceRemoved(deviceId: Int) = Unit
        override fun onInputDeviceChanged(deviceId: Int) = Unit
    }

    // shortcut: polls usage events every 2 s like ProfileService; an accessibility service would be instant.
    private val pollForeground = object : Runnable {
        override fun run() {
            val now = ForegroundApp.current(this@AutomationService)
            if (now != null && now != foreground) {
                foreground = now
                rules.filter { it.trigger == APP && it.triggerPackage == now }.forEach(::run)
            }
            handler.postDelayed(this, POLL_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ShizukuBridge.init(applicationContext)
        store = ProfileStore(this)
        audio = getSystemService(AudioManager::class.java)
        input = getSystemService(InputManager::class.java)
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
        registerReceiver(receiver, IntentFilter(Intent.ACTION_POWER_CONNECTED))
        audio.registerAudioDeviceCallback(audioCallback, handler)
        input.registerInputDeviceListener(inputListener, handler)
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
        super.onDestroy()
    }

    private fun reload() {
        rules = AutoRule.parse(store.automations)
        handler.removeCallbacks(pollForeground)
        if (rules.any { it.trigger == APP }) {
            foreground = ForegroundApp.current(this)
            handler.postDelayed(pollForeground, POLL_MS)
        }
    }

    private fun fire(trigger: String) {
        Log.i(TAG, "trigger $trigger")
        rules.filter { it.trigger == trigger }.forEach(::run)
    }

    private fun run(rule: AutoRule) = rule.actions.forEach { step ->
        when (step.kind) {
            OPEN_APP -> step.packageName?.let(::openApp)
            ROTATION -> setRotation(step.on)
            DND -> ShizukuBridge.setDnd(step.on)
        }
    }

    private fun openApp(packageName: String) {
        val launch = packageManager.getLaunchIntentForPackage(packageName)?.component ?: return
        // Android blocks activity starts from the background; the shell is allowed to.
        ShizukuBridge.startActivity(launch.flattenToString()) { ok ->
            if (!ok) runCatching { startActivity(Intent().setComponent(launch).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }

    // WRITE_SECURE_SETTINGS (granted in setup) also lets the app write system settings.
    private fun setRotation(on: Boolean) = runCatching {
        Settings.System.putInt(contentResolver, Settings.System.ACCELEROMETER_ROTATION, if (on) 1 else 0)
    }.onFailure { Log.w(TAG, "rotation failed", it) }

    companion object {
        private const val TAG = "OriginAutomation"
        private const val CHANNEL_ID = "automation"
        private const val NOTIFICATION_ID = 31
        private const val POLL_MS = 2_000L

        const val HEADPHONES = "headphones"
        const val GAMEPAD = "gamepad"
        const val CHARGER = "charger"
        const val APP = "app"
        const val OPEN_APP = "openApp"
        const val ROTATION = "rotation"
        const val DND = "dnd"

        private val BT_HEADPHONES = setOf(
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER,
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
