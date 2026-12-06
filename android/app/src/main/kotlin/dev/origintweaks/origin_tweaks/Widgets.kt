package dev.origintweaks.origin_tweaks

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Icon
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.AlarmClock
import android.view.View
import android.widget.RemoteViews
import java.io.ByteArrayOutputStream
import java.time.DayOfWeek
import java.time.format.TextStyle
import java.util.Calendar
import java.util.Locale
import kotlin.math.min
import kotlin.math.roundToInt

/** What a provider shows and how a fresh one looks. */
data class WidgetKind(val kind: String, val default: WidgetStyle, val defaultCells: Pair<Int, Int>)

/**
 * Home-screen widgets. Each placed widget has its own [WidgetStyle], edited in the app's Widgets
 * tab. Text is drawn with bundled fonts into bitmaps, redrawn every minute by [WidgetTicker];
 * without that access the clocks fall back to self-ticking TextClocks in the system font.
 */
abstract class StyledWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { WidgetViews.update(context, manager, it, javaClass) }
        WidgetViews.scheduleFallbackRefresh(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        WidgetViews.update(context, manager, id, javaClass)

    override fun onDeleted(context: Context, ids: IntArray) = ids.forEach { WidgetStore.remove(context, it) }
}

class SplitClockWidget : StyledWidget()
class DigitalClockWidget : StyledWidget()
class AnalogClockWidget : StyledWidget()
class StackClockWidget : StyledWidget()

class CalendarClockWidget : StyledWidget() {
    companion object {
        /** Narrow weekday initials, then the weeks of [today]'s month, with today marked. */
        fun monthRows(today: Calendar): List<List<Pair<String, Int>>> {
            val first = today.firstDayOfWeek
            // Narrow names ("S M T", "อา จ อ"): short ones don't fit and can't be cut safely in Thai.
            val header = (0 until 7).map { offset ->
                val calendarDay = (first - 1 + offset) % 7 + 1 // Calendar: 1 = Sunday
                DayOfWeek.of((calendarDay + 5) % 7 + 1).getDisplayName(TextStyle.NARROW, Locale.getDefault()) to
                    R.layout.widget_calendar_weekday
            }
            val month = (today.clone() as Calendar).apply { set(Calendar.DAY_OF_MONTH, 1) }
            val lead = (month.get(Calendar.DAY_OF_WEEK) - first + 7) % 7
            val days = month.getActualMaximum(Calendar.DAY_OF_MONTH)
            val day = today.get(Calendar.DAY_OF_MONTH)
            val cells = List(lead) { "" to R.layout.widget_calendar_day } +
                (1..days).map { it.toString() to if (it == day) R.layout.widget_calendar_today else R.layout.widget_calendar_day }
            return listOf(header) + cells.chunked(7).map { it + List(7 - it.size) { "" to R.layout.widget_calendar_day } }
        }
    }
}

class BatteryWidget : StyledWidget()
class MusicWidget : StyledWidget()

object WidgetViews {
    private const val WHITE = 0xFFFFFFFF.toInt()

    val KINDS: Map<Class<out StyledWidget>, WidgetKind> = linkedMapOf(
        SplitClockWidget::class.java to WidgetKind("clock", WidgetStyle("split", "anton", WHITE), 4 to 2),
        DigitalClockWidget::class.java to WidgetKind("clock", WidgetStyle("thin", "outfit"), 4 to 2),
        AnalogClockWidget::class.java to WidgetKind("clock", WidgetStyle("analog"), 2 to 2),
        StackClockWidget::class.java to WidgetKind("clock", WidgetStyle("stack", "bai"), 2 to 2),
        CalendarClockWidget::class.java to WidgetKind("clock", WidgetStyle("calendar", "kanitLight"), 4 to 2),
        BatteryWidget::class.java to WidgetKind("battery", WidgetStyle("ring", "bai", WHITE), 2 to 2),
        MusicWidget::class.java to WidgetKind("music", WidgetStyle("card"), 4 to 2),
    )

    fun kindOf(provider: Class<*>) = KINDS[provider] ?: KINDS.getValue(DigitalClockWidget::class.java)

    fun providerOf(id: Int, context: Context): Class<out StyledWidget>? =
        AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider?.className
            ?.let { name -> KINDS.keys.firstOrNull { it.name == name } }

    fun style(context: Context, id: Int, provider: Class<*>) = WidgetStore.get(context, id, kindOf(provider).default)

    fun update(context: Context, manager: AppWidgetManager, id: Int, provider: Class<*>) {
        val kind = kindOf(provider)
        val (w, h) = sizeDp(manager.getAppWidgetOptions(id), kind)
        val views = runCatching { build(context, kind.kind, style(context, id, provider), w, h) }
            .getOrElse { RemoteViews(context.packageName, R.layout.widget_clock_digital) }
        manager.updateAppWidget(id, views)
    }

    fun updateAll(context: Context, kind: String? = null) {
        val manager = AppWidgetManager.getInstance(context)
        KINDS.forEach { (provider, info) ->
            if (kind != null && info.kind != kind) return@forEach
            manager.getAppWidgetIds(ComponentName(context, provider)).forEach { update(context, manager, it, provider) }
        }
    }

    /** Every placed widget, for the app's Widgets tab. */
    fun placed(context: Context): List<Map<String, Any>> {
        val manager = AppWidgetManager.getInstance(context)
        return KINDS.flatMap { (provider, info) ->
            manager.getAppWidgetIds(ComponentName(context, provider)).map { id ->
                val (w, h) = sizeDp(manager.getAppWidgetOptions(id), info)
                mapOf("id" to id, "kind" to info.kind, "width" to w, "height" to h) + style(context, id, provider).toMap()
            }
        }
    }

    fun build(context: Context, kind: String, style: WidgetStyle, widthDp: Int, heightDp: Int): RemoteViews {
        val density = min(context.resources.displayMetrics.density, 3f)
        val w = (widthDp * density).roundToInt().coerceAtLeast(1)
        val h = (heightDp * density).roundToInt().coerceAtLeast(1)
        val renderer = WidgetRenderer(context)
        return when (kind) {
            "battery" -> {
                val (percent, charging) = batteryLevel(context)
                bitmapViews(context, renderer.battery(style, w, h, percent, charging), null)
            }
            "music" -> music(context, renderer, style, w, h)
            else -> clock(context, renderer, style, w, h)
        }
    }

    private fun clock(context: Context, renderer: WidgetRenderer, style: WidgetStyle, w: Int, h: Int): RemoteViews {
        val tap = openClock(context)
        if (style.style == "analog") {
            return RemoteViews(context.packageName, R.layout.widget_clock_analog).apply {
                setOnClickPendingIntent(R.id.widget_root, tap)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setIcon(R.id.analog_clock, "setSecondHand",
                        Icon.createWithResource(context, R.drawable.widget_clock_second).setTint(style.accent))
                }
            }
        }
        if (!WidgetTicker.isGranted(context)) return fallbackClock(context, style, tap)
        return bitmapViews(context, renderer.clock(style, w, h), tap)
    }

    /** System-font clocks that tick by themselves, for when the ticker has no access. */
    private fun fallbackClock(context: Context, style: WidgetStyle, tap: PendingIntent): RemoteViews {
        val layout = when (style.style) {
            "stack" -> R.layout.widget_clock_stack
            "calendar" -> R.layout.widget_clock_calendar
            else -> R.layout.widget_clock_digital
        }
        return RemoteViews(context.packageName, layout).apply {
            setOnClickPendingIntent(R.id.widget_root, tap)
            if (layout != R.layout.widget_clock_calendar) return@apply
            removeAllViews(R.id.calendar_grid)
            CalendarClockWidget.monthRows(Calendar.getInstance()).forEach { row ->
                val rowViews = RemoteViews(context.packageName, R.layout.widget_calendar_row)
                row.forEach { (text, cell) ->
                    rowViews.addView(R.id.calendar_row, RemoteViews(context.packageName, cell).apply {
                        setTextViewText(R.id.calendar_cell, text)
                    })
                }
                addView(R.id.calendar_grid, rowViews)
            }
        }
    }

    private fun music(context: Context, renderer: WidgetRenderer, style: WidgetStyle, w: Int, h: Int): RemoteViews {
        val state = MusicSource.state(context)
        val empty = context.getString(if (WidgetTicker.isGranted(context)) R.string.widget_music_idle else R.string.widget_music_access)
        val playIcon = if (state?.playing == true) R.drawable.ic_music_pause else R.drawable.ic_music_play
        val open = state?.launch ?: openApp(context)
        val layout = when (style.style) {
            "art" -> R.layout.widget_music_art
            "pill" -> R.layout.widget_music_pill
            else -> R.layout.widget_music_card
        }
        return RemoteViews(context.packageName, layout).apply {
            when (style.style) {
                "art" -> {
                    val size = min(w, h)
                    setImageViewBitmap(R.id.music_art, state?.art?.let { renderer.roundedArt(it, size, 0.12f, fade = true) }
                        ?: renderer.musicCard(size, size, null, size * 0.12f))
                    setImageViewBitmap(R.id.music_text, renderer.musicText(state, style, (size * 0.62f).toInt(), (size * 0.26f).toInt(), empty))
                }
                "pill" -> {
                    setImageViewBitmap(R.id.music_bg, renderer.musicCard(w, h, state?.art, h / 2f))
                    val artSize = (h * 0.72f).toInt()
                    setImageViewBitmap(R.id.music_art, state?.art?.let { renderer.roundedArt(it, artSize, 0.5f) }
                        ?: renderer.musicCard(artSize, artSize, null, artSize / 2f))
                    setImageViewBitmap(R.id.music_text, renderer.musicText(state, style, (w - artSize - h * 2.2f).toInt().coerceAtLeast(1), (h * 0.7f).toInt(), empty))
                }
                else -> {
                    setImageViewBitmap(R.id.music_bg, renderer.musicCard(w, h, state?.art, min(w, h) * 0.12f))
                    val artSize = (h * 0.78f).toInt()
                    setImageViewBitmap(R.id.music_art, state?.art?.let { renderer.roundedArt(it, artSize, 0.14f) }
                        ?: renderer.musicCard(artSize, artSize, null, artSize * 0.14f))
                    setImageViewBitmap(R.id.music_text, renderer.musicText(state, style, (w - artSize - h * 0.4f).toInt().coerceAtLeast(1), (h * 0.5f).toInt(), empty))
                }
            }
            setImageViewResource(R.id.music_play, playIcon)
            listOf(R.id.music_prev to MediaControlReceiver.PREVIOUS, R.id.music_play to MediaControlReceiver.PLAY_PAUSE, R.id.music_next to MediaControlReceiver.NEXT)
                .forEach { (view, action) -> setOnClickPendingIntent(view, MediaControlReceiver.intent(context, action)) }
            setOnClickPendingIntent(R.id.widget_root, open)
        }
    }

    private fun bitmapViews(context: Context, bitmap: Bitmap, tap: PendingIntent?) =
        RemoteViews(context.packageName, R.layout.widget_bitmap).apply {
            setImageViewBitmap(R.id.widget_image, bitmap)
            tap?.let { setOnClickPendingIntent(R.id.widget_root, it) }
        }

    /** A PNG of the widget for the app's editor: the same views the launcher gets. */
    fun preview(context: Context, kind: String, style: WidgetStyle, widthDp: Int, heightDp: Int): ByteArray {
        val density = context.resources.displayMetrics.density
        val w = (widthDp * density).roundToInt().coerceAtLeast(1)
        val h = (heightDp * density).roundToInt().coerceAtLeast(1)
        val view = build(context, kind, style, widthDp, heightDp).apply(context, null)
        view.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
        view.layout(0, 0, w, h)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap))
        return ByteArrayOutputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    }

    /** Portrait size: min width × max height, as launchers report it. */
    private fun sizeDp(options: Bundle, kind: WidgetKind): Pair<Int, Int> {
        val w = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        val h = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        return if (w > 0 && h > 0) w to h else kind.defaultCells.first * 90 to kind.defaultCells.second * 90
    }

    fun batteryLevel(context: Context): Pair<Int, Boolean> {
        val battery = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
        val percent = if (level < 0 || scale <= 0) 0 else level * 100 / scale
        return percent to ((battery?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0)
    }

    /** Without the ticker, refresh every ~15 min so battery and the calendar date move on. */
    fun scheduleFallbackRefresh(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val pending = PendingIntent.getBroadcast(context, 0, Intent(context, WidgetRefreshReceiver::class.java), PendingIntent.FLAG_IMMUTABLE)
        if (WidgetTicker.isGranted(context)) {
            alarms.cancel(pending)
        } else {
            alarms.setInexactRepeating(
                AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_FIFTEEN_MINUTES,
                AlarmManager.INTERVAL_FIFTEEN_MINUTES, pending,
            )
        }
    }

    /** Tapping a clock opens the system clock app, like iOS. */
    private fun openClock(context: Context): PendingIntent = PendingIntent.getActivity(
        context, 1, Intent(AlarmClock.ACTION_SHOW_ALARMS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE,
    )

    fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context, 2, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE,
    )
}

class WidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = WidgetViews.updateAll(context)
}

/** Saves the style chosen in the app for a widget the launcher just placed. */
class WidgetPinnedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val provider = intent.getStringExtra(EXTRA_PROVIDER)?.let { name -> WidgetViews.KINDS.keys.firstOrNull { it.name == name } }
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID || provider == null) return
        WidgetStore.set(context, id, WidgetStyle.decode(intent.getStringExtra(EXTRA_STYLE), WidgetViews.kindOf(provider).default))
        WidgetViews.update(context, AppWidgetManager.getInstance(context), id, provider)
    }

    companion object {
        const val EXTRA_PROVIDER = "provider"
        const val EXTRA_STYLE = "style"
    }
}
