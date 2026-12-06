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
import android.graphics.Bitmap
import android.graphics.drawable.Icon
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log

/**
 * iOS Dynamic Island behaviours that OriginOS does not ship: an idle pill, and short alerts for
 * ringer mode, Do Not Disturb and headphones. OriginOS already owns music, calls, timers,
 * recorder, hotspot, charging and low-battery islands, so those are left alone. These broadcasts cannot be
 * manifest-registered on API 26+, hence a foreground service.
 */
class IslandService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var store: ProfileStore
    private lateinit var manager: NotificationManager
    private lateinit var audio: AudioManager
    private var ringer = -1
    private var dnd = false
    private var audioReady = false
    private var idleShown = false
    private var musicPlaying = false
    private val controllers = mutableListOf<MediaController>()

    // A playing app (music) brings its own island; the idle pill would sit on top of it.
    private val mediaCallback = object : MediaController.Callback() {
        override fun onPlaybackStateChanged(state: PlaybackState?) = onMusicChanged()
    }
    private val sessionsChanged = MediaSessionManager.OnActiveSessionsChangedListener { watchSessions(it.orEmpty()) }
    private val showIdleAgain = Runnable { syncIdle() }

    // vivo shows one island per app and never redraws an update, only a fresh post. So an alert
    // removes the service notification (and the idle pill on it), and ending it posts both anew.
    private val endAlert = Runnable {
        cancelIsland(ALERT_ID)
        startInForeground()
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                AudioManager.RINGER_MODE_CHANGED_ACTION -> {
                    val mode = intent.getIntExtra(AudioManager.EXTRA_RINGER_MODE, -1)
                    if (mode != ringer && ringer != -1 && store.islandEnabled(RINGER)) alertRinger(mode)
                    ringer = mode
                }
                NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED -> {
                    val on = manager.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL
                    if (on != dnd && store.islandEnabled(FOCUS)) alertFocus(on)
                    dnd = on
                }
            }
        }
    }

    private val audioCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) {
            // The first call lists devices already connected at registration; not news.
            if (!audioReady) {
                audioReady = true
                return
            }
            val device = added.firstOrNull { it.isSink && it.type in HEADPHONE_TYPES } ?: return
            if (store.islandEnabled(AUDIO)) alertAudio(device.productName?.toString())
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        store = ProfileStore(this)
        manager = getSystemService(NotificationManager::class.java)
        audio = getSystemService(AudioManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, getString(R.string.island_channel), NotificationManager.IMPORTANCE_LOW).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            },
        )
        // The service's own notification: minimized to a one-line row at the bottom of the shade.
        manager.createNotificationChannel(
            NotificationChannel(STATUS_CHANNEL_ID, getString(R.string.island_status_channel), NotificationManager.IMPORTANCE_MIN)
                .apply { setShowBadge(false) },
        )
        OriginIsland.registerScene(manager, packageName)
        ringer = audio.ringerMode
        dnd = manager.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL
        startInForeground()
        registerReceiver(receiver, IntentFilter().apply {
            addAction(AudioManager.RINGER_MODE_CHANGED_ACTION)
            addAction(NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED)
        })
        audio.registerAudioDeviceCallback(audioCallback, handler)
        // Needs the widget ticker's notification access; without it the pill just stays.
        runCatching {
            val sessions = getSystemService(MediaSessionManager::class.java)
            sessions.addOnActiveSessionsChangedListener(sessionsChanged, WidgetTicker.component(this), handler)
            watchSessions(sessions.getActiveSessions(WidgetTicker.component(this)))
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_TEST) test(intent.getStringExtra(EXTRA_KIND)) else syncIdle()
        return START_STICKY
    }

    override fun onDestroy() {
        unregisterReceiver(receiver)
        audio.unregisterAudioDeviceCallback(audioCallback)
        runCatching { getSystemService(MediaSessionManager::class.java).removeOnActiveSessionsChangedListener(sessionsChanged) }
        controllers.forEach { it.unregisterCallback(mediaCallback) }
        handler.removeCallbacksAndMessages(null)
        stopForeground(STOP_FOREGROUND_REMOVE)
        cancelIsland(STATUS_ID)
        cancelIsland(ALERT_ID)
        super.onDestroy()
    }

    private fun test(kind: String?) = when (kind) {
        RINGER -> alertRinger(if (ringer == AudioManager.RINGER_MODE_NORMAL) AudioManager.RINGER_MODE_SILENT else AudioManager.RINGER_MODE_NORMAL)
        FOCUS -> alertFocus(!dnd)
        AUDIO -> alertAudio(null)
        else -> alert(R.drawable.ic_tile_on, getString(R.string.island_test_left), getString(R.string.island_test_right), OriginIsland.TEAL)
    }

    private fun icon(res: Int, tint: Int? = null) = Icon.createWithResource(this, res).apply { tint?.let(::setTint) }

    private fun openApp() =
        PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)

    private fun builder(title: String, text: String) = Notification.Builder(this, CHANNEL_ID)
        .setSmallIcon(R.drawable.ic_tile_on)
        .setContentTitle(title)
        .setContentText(text)
        .setOngoing(true)
        .setOnlyAlertOnce(true)
        .setVisibility(Notification.VISIBILITY_PUBLIC)
        .setContentIntent(openApp())

    /**
     * The service's notification. With idle on it carries the empty pill (and shows no shade
     * row); otherwise it is a minimized one-line row.
     */
    private fun statusNotification(): Notification {
        val status = Notification.Builder(this, STATUS_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_tile_on)
            .setContentTitle(getString(R.string.island_running))
            .setOngoing(true)
            .setContentIntent(openApp())
        if (!idleWanted()) return status.build()
        val clear = Icon.createWithBitmap(Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888))
        return status.addExtras(OriginIsland.idle(clear, BLANK, openApp())).build()
    }

    private fun idleWanted() = store.islandEnabled(IDLE) && !musicPlaying

    private fun watchSessions(active: List<MediaController>) {
        controllers.forEach { it.unregisterCallback(mediaCallback) }
        controllers.clear()
        active.forEach {
            it.registerCallback(mediaCallback, handler)
            controllers += it
        }
        onMusicChanged()
    }

    private fun onMusicChanged() {
        val playing = controllers.any { it.playbackState?.state in PLAYING_STATES }
        if (playing == musicPlaying) return
        musicPlaying = playing
        handler.removeCallbacks(showIdleAgain)
        // Hide at once; come back only after vivo has dropped the paused music island.
        if (playing) syncIdle() else handler.postDelayed(showIdleAgain, IDLE_RETURN_MS)
    }

    private fun startInForeground() {
        idleShown = idleWanted()
        val status = statusNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(STATUS_ID, status, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(STATUS_ID, status)
        }
    }

    /** Re-posts the service notification fresh when idle was toggled (an update isn't redrawn). */
    private fun syncIdle() {
        val idle = idleWanted()
        if (idle == idleShown || handler.hasCallbacks(endAlert)) return
        stopForeground(STOP_FOREGROUND_REMOVE)
        // vivo's tagged island copy outlives the removed notification, so drop it too.
        manager.cancel(SUPERX_TAG, STATUS_ID)
        startInForeground()
    }

    private fun alertRinger(mode: Int) {
        val (res, label, color) = when (mode) {
            AudioManager.RINGER_MODE_SILENT -> Triple(R.drawable.ic_island_bell_off, R.string.island_silent_on, OriginIsland.RED)
            AudioManager.RINGER_MODE_VIBRATE -> Triple(R.drawable.ic_island_vibrate, R.string.island_vibrate, OriginIsland.ORANGE)
            else -> Triple(R.drawable.ic_island_bell, R.string.island_ring, OriginIsland.GRAY)
        }
        alert(res, getString(R.string.island_ringer), getString(label), color)
    }

    private fun alertFocus(on: Boolean) = alert(
        R.drawable.ic_island_moon, getString(R.string.island_focus),
        getString(if (on) R.string.island_on else R.string.island_off),
        if (on) OriginIsland.INDIGO else OriginIsland.GRAY,
    )

    private fun alertAudio(name: String?) = alert(
        R.drawable.ic_island_headphones,
        name?.takeIf { it.isNotBlank() } ?: getString(R.string.island_headphones),
        getString(R.string.island_connected), OriginIsland.BLUE,
    )

    private fun alert(res: Int, label: String, value: String, color: Int) =
        post(label, value, OriginIsland.alert(label, value, icon(res, color), color, openApp()))

    private fun post(title: String, text: String, extras: Bundle) {
        try {
            if (!handler.hasCallbacks(endAlert)) {
                stopForeground(STOP_FOREGROUND_REMOVE)
                manager.cancel(SUPERX_TAG, STATUS_ID)
            }
            manager.notify(ALERT_ID, builder(title, text).addExtras(extras).build())
        } catch (e: Exception) {
            Log.w(TAG, "island post failed", e)
        }
        handler.removeCallbacks(endAlert)
        handler.postDelayed(endAlert, ALERT_MS)
    }

    private fun cancelIsland(id: Int) {
        runCatching {
            manager.notify(id, Notification.Builder(this, CHANNEL_ID).setSmallIcon(R.drawable.ic_tile_on)
                .addExtras(OriginIsland.endExtras()).build())
        }
        manager.cancel(id)
        // vivo re-posts island notifications under its own tag; that copy must go too.
        manager.cancel(SUPERX_TAG, id)
    }

    companion object {
        private const val TAG = "IslandService"
        private const val CHANNEL_ID = "origin_island"
        private const val STATUS_CHANNEL_ID = "origin_island_status"
        private const val STATUS_ID = 3000
        private const val ALERT_ID = 3002
        private const val ALERT_MS = 3000L
        // vivo keeps a paused music island 5-9 s (measured on OriginOS 17); return once it's gone.
        private const val IDLE_RETURN_MS = 9000L
        private val PLAYING_STATES = setOf(PlaybackState.STATE_PLAYING, PlaybackState.STATE_BUFFERING)
        private const val ACTION_TEST = "dev.origintweaks.ISLAND_TEST"
        private const val EXTRA_KIND = "kind"
        private const val BLANK = "\u200B"
        private const val SUPERX_TAG = "VIVO_SUPERX_TAG"
        private val HEADPHONE_TYPES = setOf(
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER,
            AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_USB_HEADSET,
        )

        const val IDLE = "idle"
        const val RINGER = "ringer"
        const val FOCUS = "focus"
        const val AUDIO = "audio"
        val FEATURES = listOf(IDLE, RINGER, FOCUS, AUDIO)

        fun sync(context: Context) {
            val intent = Intent(context, IslandService::class.java)
            if (ProfileStore(context).islandNeedsService) {
                try { context.startForegroundService(intent) } catch (e: Exception) { Log.w(TAG, "cannot start", e) }
            } else {
                context.stopService(intent)
                // A killed process never ran onDestroy; vivo's tagged copies would linger.
                context.getSystemService(NotificationManager::class.java)?.let { manager ->
                    listOf(STATUS_ID, ALERT_ID).forEach { manager.cancel(SUPERX_TAG, it) }
                }
            }
        }

        fun test(context: Context, kind: String?) {
            try {
                context.startForegroundService(
                    Intent(context, IslandService::class.java).setAction(ACTION_TEST).putExtra(EXTRA_KIND, kind),
                )
            } catch (e: Exception) {
                Log.w(TAG, "cannot start", e)
            }
            // Test-only start: let sync stop it again if no feature is on.
            if (!ProfileStore(context).islandNeedsService) {
                Handler(Looper.getMainLooper()).postDelayed({ sync(context) }, ALERT_MS + 500)
            }
        }
    }
}
