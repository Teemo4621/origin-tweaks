package dev.origintweaks.origin_tweaks

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.service.notification.NotificationListenerService

/**
 * Keeps bitmap widgets live. A notification listener is bound by the system for as long as the
 * user grants access, so it can hold the minute tick and media-session callbacks without a
 * foreground notification. It ignores the notifications themselves.
 */
class WidgetTicker : NotificationListenerService() {
    private val handler = Handler(Looper.getMainLooper())
    private var sessions: MediaSessionManager? = null
    private val controllers = mutableListOf<MediaController>()
    private var lastBattery: Pair<Int, Boolean>? = null

    private val refreshMusic = Runnable { WidgetViews.updateAll(this, "music") }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_BATTERY_CHANGED -> {
                    val battery = WidgetViews.batteryLevel(context)
                    if (battery != lastBattery) {
                        lastBattery = battery
                        WidgetViews.updateAll(context, "battery")
                    }
                }
                // Nobody sees a clock with the screen off; catch up when it comes back on.
                else -> if (getSystemService(PowerManager::class.java).isInteractive) {
                    WidgetViews.updateAll(context, "clock")
                    if (MusicSource.state(context)?.playing == true) WidgetViews.updateAll(context, "music")
                }
            }
        }
    }

    private val mediaCallback = object : MediaController.Callback() {
        override fun onPlaybackStateChanged(state: PlaybackState?) = scheduleMusic()
        override fun onMetadataChanged(metadata: MediaMetadata?) = scheduleMusic()
    }

    private val sessionsChanged = MediaSessionManager.OnActiveSessionsChangedListener { watch(it.orEmpty()) }

    override fun onListenerConnected() {
        registerReceiver(receiver, IntentFilter().apply {
            addAction(Intent.ACTION_TIME_TICK)
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_BATTERY_CHANGED)
        })
        sessions = getSystemService(MediaSessionManager::class.java).also { manager ->
            runCatching {
                manager.addOnActiveSessionsChangedListener(sessionsChanged, component(this), handler)
                watch(manager.getActiveSessions(component(this)))
            }
        }
        WidgetViews.updateAll(this)
        WidgetViews.scheduleFallbackRefresh(this)
    }

    override fun onListenerDisconnected() {
        runCatching { unregisterReceiver(receiver) }
        sessions?.removeOnActiveSessionsChangedListener(sessionsChanged)
        watch(emptyList())
        WidgetViews.updateAll(this)
    }

    private fun watch(active: List<MediaController>) {
        controllers.forEach { it.unregisterCallback(mediaCallback) }
        controllers.clear()
        active.forEach {
            it.registerCallback(mediaCallback, handler)
            controllers += it
        }
        scheduleMusic()
    }

    /** Players fire several callbacks per track change; draw once. */
    private fun scheduleMusic() {
        handler.removeCallbacks(refreshMusic)
        handler.postDelayed(refreshMusic, 200)
    }

    companion object {
        fun component(context: Context) = ComponentName(context, WidgetTicker::class.java)

        fun isGranted(context: Context) =
            context.getSystemService(NotificationManager::class.java).isNotificationListenerAccessGranted(component(context))
    }
}

/** The media session a music widget shows: the playing one, else the most recent. */
object MusicSource {
    data class State(
        val title: String,
        val artist: String,
        val art: Bitmap?,
        val playing: Boolean,
        val position: Long,
        val duration: Long,
        val launch: PendingIntent?,
    )

    fun controller(context: Context): MediaController? = runCatching {
        val active = context.getSystemService(MediaSessionManager::class.java).getActiveSessions(WidgetTicker.component(context))
        active.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING } ?: active.firstOrNull()
    }.getOrNull()

    fun state(context: Context): State? {
        val controller = controller(context) ?: return null
        val metadata = controller.metadata ?: return null
        val title = metadata.getString(MediaMetadata.METADATA_KEY_TITLE)
            ?: metadata.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE) ?: return null
        val playback = controller.playbackState
        val playing = playback?.state == PlaybackState.STATE_PLAYING
        val position = playback?.let {
            val elapsed = if (playing) ((SystemClock.elapsedRealtime() - it.lastPositionUpdateTime) * it.playbackSpeed).toLong() else 0L
            it.position + elapsed
        } ?: 0L
        return State(
            title = title,
            artist = metadata.getString(MediaMetadata.METADATA_KEY_ARTIST)
                ?: metadata.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST) ?: "",
            art = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
                ?: metadata.getBitmap(MediaMetadata.METADATA_KEY_ART)
                ?: metadata.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON),
            playing = playing,
            position = position,
            duration = metadata.getLong(MediaMetadata.METADATA_KEY_DURATION),
            launch = controller.sessionActivity,
        )
    }
}

/** Previous / play-pause / next buttons on the music widget. */
class MediaControlReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val controls = MusicSource.controller(context)?.transportControls ?: return
        when (intent.action) {
            PREVIOUS -> controls.skipToPrevious()
            NEXT -> controls.skipToNext()
            PLAY_PAUSE -> if (MusicSource.state(context)?.playing == true) controls.pause() else controls.play()
        }
    }

    companion object {
        const val PREVIOUS = "dev.origintweaks.music.PREVIOUS"
        const val PLAY_PAUSE = "dev.origintweaks.music.PLAY_PAUSE"
        const val NEXT = "dev.origintweaks.music.NEXT"

        fun intent(context: Context, action: String): PendingIntent = PendingIntent.getBroadcast(
            context, action.hashCode(), Intent(context, MediaControlReceiver::class.java).setAction(action), PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
