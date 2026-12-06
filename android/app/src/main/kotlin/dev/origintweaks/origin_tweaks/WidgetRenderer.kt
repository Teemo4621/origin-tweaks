package dev.origintweaks.origin_tweaks

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.text.TextPaint
import android.text.TextUtils
import android.text.format.DateFormat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import kotlin.math.min

/**
 * Draws widget content into bitmaps with the bundled fonts. Every style is transparent: white
 * text with a soft shadow so it reads on any wallpaper, and one accent color.
 */
class WidgetRenderer(private val context: Context) {
    private val assets = context.assets

    fun clock(style: WidgetStyle, width: Int, height: Int, now: Calendar = Calendar.getInstance()): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val (hour, minute) = timeParts(now)
        when (style.style) {
            "thin" -> thin(canvas, style, width, height, "$hour:$minute", now)
            "stack" -> stack(canvas, style, width, height, hour, minute)
            "calendar" -> calendar(canvas, style, width, height, "$hour:$minute", now)
            else -> split(canvas, style, width, height, hour, minute, now)
        }
        return bitmap
    }

    /** Hours solid, minutes outlined: the look of a launcher's big home-screen clock. */
    private fun split(canvas: Canvas, style: WidgetStyle, w: Int, h: Int, hour: String, minute: String, now: Calendar) {
        val timeHeight = if (style.showDate) h * 0.74f else h * 0.92f
        val paint = digits(style.font)
        fit(paint, "$hour:$minute", w * 0.94f, timeHeight * 0.9f)
        val bounds = Rect().also { paint.getTextBounds("0", 0, 1, it) }
        val baseline = (timeHeight + bounds.height()) / 2f
        val colon = ":"
        val total = paint.measureText(hour) + paint.measureText(colon) + paint.measureText(minute)
        var x = (w - total) / 2f
        canvas.drawText(hour, x, baseline, paint)
        x += paint.measureText(hour)
        canvas.drawText(colon, x, baseline, paint)
        x += paint.measureText(colon)
        val outline = Paint(paint).apply {
            this.style = Paint.Style.STROKE
            strokeWidth = paint.textSize * 0.022f
            color = style.accent
        }
        canvas.drawText(minute, x, baseline, outline)
        if (style.showDate) {
            val date = label(h * 0.085f, Color.argb(220, 255, 255, 255)).apply { letterSpacing = 0.18f }
            val text = format("EEE, d MMM", now).uppercase(Locale.getDefault())
            canvas.drawText(text, (w - date.measureText(text)) / 2f, timeHeight + (h - timeHeight) * 0.62f, date)
        }
    }

    /** Big light time with the weekday and date under it, iOS StandBy style. */
    private fun thin(canvas: Canvas, style: WidgetStyle, w: Int, h: Int, time: String, now: Calendar) {
        val timeHeight = if (style.showDate) h * 0.72f else h * 0.92f
        val paint = digits(style.font)
        fit(paint, time, w * 0.92f, timeHeight * 0.86f)
        val bounds = Rect().also { paint.getTextBounds("0", 0, 1, it) }
        canvas.drawText(time, (w - paint.measureText(time)) / 2f, (timeHeight + bounds.height()) / 2f, paint)
        if (!style.showDate) return
        val size = h * 0.1f
        val weekday = label(size, style.accent, bold = true)
        val date = label(size, Color.argb(220, 255, 255, 255))
        val first = format("EEEE", now) + "  "
        val second = format("d MMMM", now)
        val total = weekday.measureText(first) + date.measureText(second)
        val x = (w - total) / 2f
        val y = timeHeight + (h - timeHeight) * 0.6f
        canvas.drawText(first, x, y, weekday)
        canvas.drawText(second, x + weekday.measureText(first), y, date)
    }

    /** Hours over minutes, poster-sized, minutes in the accent. */
    private fun stack(canvas: Canvas, style: WidgetStyle, w: Int, h: Int, hour: String, minute: String) {
        val paint = digits(style.font)
        fit(paint, "00", w * 0.9f, h * 0.42f)
        val bounds = Rect().also { paint.getTextBounds("0", 0, 1, it) }
        val gap = h * 0.06f
        val top = (h - bounds.height() * 2 - gap) / 2f
        canvas.drawText(hour, (w - paint.measureText(hour)) / 2f, top + bounds.height(), paint)
        paint.color = style.accent
        canvas.drawText(minute, (w - paint.measureText(minute)) / 2f, top + bounds.height() * 2 + gap, paint)
    }

    /** Time and day on the left, this month on the right with today circled. */
    private fun calendar(canvas: Canvas, style: WidgetStyle, w: Int, h: Int, time: String, now: Calendar) {
        val left = w * 0.46f
        val pad = w * 0.03f
        val weekday = label(h * 0.1f, style.accent, bold = true)
        val digits = digits(style.font)
        fit(digits, time, left - pad * 2, h * 0.38f)
        val bounds = Rect().also { digits.getTextBounds("0", 0, 1, it) }
        val date = label(h * 0.09f, Color.argb(200, 255, 255, 255))
        val block = weekday.textSize + bounds.height() + date.textSize + h * 0.12f
        var y = (h - block) / 2f + weekday.textSize
        canvas.drawText(format("EEEE", now), pad, y, weekday)
        y += h * 0.06f + bounds.height()
        canvas.drawText(time, pad, y, digits)
        y += h * 0.06f + date.textSize
        canvas.drawText(format("d MMMM yyyy", now), pad, y, date)

        val rows = CalendarClockWidget.monthRows(now)
        val gridW = w - left - pad
        val cell = min(gridW / 7f, h / rows.size.toFloat())
        val gridTop = (h - cell * rows.size) / 2f
        val dayPaint = label(cell * 0.42f, Color.WHITE).apply { textAlign = Paint.Align.CENTER }
        val circle = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = style.accent }
        rows.forEachIndexed { r, row ->
            row.forEachIndexed { c, (text, layout) ->
                if (text.isEmpty()) return@forEachIndexed
                val cx = left + cell * c + cell / 2f
                val cy = gridTop + cell * r + cell / 2f
                dayPaint.color = when (layout) {
                    R.layout.widget_calendar_weekday -> Color.argb(130, 255, 255, 255)
                    R.layout.widget_calendar_today -> Color.BLACK
                    else -> Color.argb(235, 255, 255, 255)
                }
                if (layout == R.layout.widget_calendar_today) canvas.drawCircle(cx, cy, cell * 0.42f, circle)
                if (layout == R.layout.widget_calendar_today) dayPaint.clearShadowLayer()
                canvas.drawText(text, cx, cy + dayPaint.textSize * 0.36f, dayPaint)
                if (layout == R.layout.widget_calendar_today) shadow(dayPaint)
            }
        }
    }

    /** Battery as a ring, or as a large number over a thin bar. */
    fun battery(style: WidgetStyle, width: Int, height: Int, percent: Int, charging: Boolean): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val level = when {
            charging -> GREEN
            percent <= 20 -> RED
            else -> style.accent
        }
        val text = "$percent"
        val digits = digits(style.font)
        if (style.style == "bar") {
            fit(digits, "100", width * 0.6f, height * 0.42f)
            val bounds = Rect().also { digits.getTextBounds("0", 0, 1, it) }
            val unit = label(digits.textSize * 0.32f, Color.argb(200, 255, 255, 255), bold = true)
            val total = digits.measureText(text) + unit.measureText("%")
            val baseline = height * 0.18f + bounds.height()
            val x = (width - total) / 2f
            canvas.drawText(text, x, baseline, digits)
            canvas.drawText("%", x + digits.measureText(text), baseline, unit)
            val barH = height * 0.09f
            val bar = RectF(width * 0.1f, height * 0.68f, width * 0.9f, height * 0.68f + barH)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(60, 255, 255, 255) }
            canvas.drawRoundRect(bar, barH / 2, barH / 2, paint)
            paint.color = level
            canvas.drawRoundRect(RectF(bar.left, bar.top, bar.left + bar.width() * percent / 100f, bar.bottom), barH / 2, barH / 2, paint)
            if (charging) bolt(canvas, width / 2f, height * 0.9f, height * 0.1f)
            return bitmap
        }
        val size = min(width, height) * 0.92f
        val stroke = size * 0.09f
        val bounds = RectF((width - size) / 2f + stroke / 2, (height - size) / 2f + stroke / 2,
            (width + size) / 2f - stroke / 2, (height + size) / 2f - stroke / 2)
        val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
            color = Color.argb(56, 255, 255, 255)
        }
        canvas.drawArc(bounds, 0f, 360f, false, ring)
        ring.color = level
        canvas.drawArc(bounds, -90f, 360f * percent / 100, false, ring)
        fit(digits, "100", size * 0.5f, size * 0.26f)
        val digitBounds = Rect().also { digits.getTextBounds("0", 0, 1, it) }
        canvas.drawText(text, (width - digits.measureText(text)) / 2f, height / 2f + digitBounds.height() / 2f, digits)
        if (charging) bolt(canvas, width / 2f, height / 2f - digitBounds.height() * 0.95f, size * 0.09f)
        return bitmap
    }

    /** Title, artist and a progress line for the music widget. */
    fun musicText(state: MusicSource.State?, style: WidgetStyle, width: Int, height: Int, emptyText: String): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val compact = style.style == "pill"
        val titleSize = if (compact) height * 0.34f else min(height * 0.2f, width * 0.08f)
        val title = label(titleSize, Color.WHITE, bold = true)
        val artist = label(titleSize * 0.82f, Color.argb(170, 255, 255, 255))
        if (state == null) {
            canvas.drawText(ellipsize(emptyText, artist, width.toFloat()), 0f, height / 2f + artist.textSize * 0.35f, artist)
            return bitmap
        }
        val lines = if (compact || style.style == "art") 2 else 3
        val lineGap = titleSize * 0.35f
        val block = title.textSize + artist.textSize + lineGap + if (lines == 3) titleSize * 1.4f else 0f
        var y = (height - block) / 2f + title.textSize * 0.85f
        canvas.drawText(ellipsize(state.title, title, width.toFloat()), 0f, y, title)
        y += artist.textSize + lineGap * 0.5f
        canvas.drawText(ellipsize(state.artist, artist, width.toFloat()), 0f, y, artist)
        if (lines == 3 && state.duration > 0) {
            val barY = y + titleSize * 0.9f
            val barH = titleSize * 0.18f
            val track = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(60, 255, 255, 255) }
            canvas.drawRoundRect(RectF(0f, barY, width.toFloat(), barY + barH), barH, barH, track)
            track.color = style.accent
            val done = width * (state.position.toFloat() / state.duration).coerceIn(0f, 1f)
            canvas.drawRoundRect(RectF(0f, barY, done, barY + barH), barH, barH, track)
        }
        return bitmap
    }

    /** Album art cropped square with rounded corners; RemoteViews can't clip. */
    fun roundedArt(art: Bitmap, size: Int, radiusFraction: Float, fade: Boolean = false): Bitmap {
        val square = min(art.width, art.height)
        val cropped = Bitmap.createBitmap(art, (art.width - square) / 2, (art.height - square) / 2, square, square)
        val scaled = Bitmap.createScaledBitmap(cropped, size, size, true)
        val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = BitmapShader(scaled, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP) }
        val rect = RectF(0f, 0f, size.toFloat(), size.toFloat())
        canvas.drawRoundRect(rect, size * radiusFraction, size * radiusFraction, paint)
        if (fade) {
            paint.shader = LinearGradient(0f, size * 0.45f, 0f, size.toFloat(), Color.TRANSPARENT, Color.argb(200, 0, 0, 0), Shader.TileMode.CLAMP)
            canvas.drawRoundRect(rect, size * radiusFraction, size * radiusFraction, paint)
        }
        return out
    }

    /** A dark rounded card tinted by the artwork's average color. */
    fun musicCard(width: Int, height: Int, art: Bitmap?, radius: Float): Bitmap {
        val out = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val tint = art?.let { Bitmap.createScaledBitmap(it, 1, 1, true).getPixel(0, 0) } ?: Color.rgb(40, 40, 44)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(215, Color.red(tint) * 45 / 100, Color.green(tint) * 45 / 100, Color.blue(tint) * 45 / 100)
        }
        Canvas(out).drawRoundRect(RectF(0f, 0f, width.toFloat(), height.toFloat()), radius, radius, paint)
        return out
    }

    private fun timeParts(now: Calendar): Pair<String, String> {
        val hour = if (DateFormat.is24HourFormat(context)) {
            "%02d".format(now.get(Calendar.HOUR_OF_DAY))
        } else {
            (now.get(Calendar.HOUR).takeIf { it != 0 } ?: 12).toString()
        }
        return hour to "%02d".format(now.get(Calendar.MINUTE))
    }

    private fun format(pattern: String, now: Calendar) =
        SimpleDateFormat(DateFormat.getBestDateTimePattern(Locale.getDefault(), pattern), Locale.getDefault()).format(now.time)

    private fun digits(font: String) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = WidgetFonts.get(assets, font)
        color = Color.WHITE
        textSize = 100f
        shadow(this)
    }

    private fun label(size: Float, color: Int, bold: Boolean = false) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = WidgetFonts.text(assets, bold)
        this.color = color
        textSize = size
        shadow(this)
    }

    private fun shadow(paint: Paint) = paint.setShadowLayer(paint.textSize * 0.08f, 0f, paint.textSize * 0.02f, Color.argb(110, 0, 0, 0))

    private fun ellipsize(text: String, paint: TextPaint, width: Float) =
        TextUtils.ellipsize(text, paint, width, TextUtils.TruncateAt.END).toString()

    private fun bolt(canvas: Canvas, cx: Float, cy: Float, size: Float) {
        val drawable = context.getDrawable(R.drawable.ic_widget_bolt)?.mutate() ?: return
        drawable.setTint(GREEN)
        drawable.setBounds((cx - size).toInt(), (cy - size).toInt(), (cx + size).toInt(), (cy + size).toInt())
        drawable.draw(canvas)
    }

    companion object {
        const val GREEN = 0xFF30D158.toInt()
        const val RED = 0xFFFF453A.toInt()

        /** Scales [paint] so [text] fits [maxWidth] and its digit height fits [maxHeight]. */
        fun fit(paint: Paint, text: String, maxWidth: Float, maxHeight: Float) {
            paint.textSize = 100f
            val bounds = Rect()
            paint.getTextBounds("0", 0, 1, bounds)
            val byWidth = 100f * maxWidth / paint.measureText(text).coerceAtLeast(1f)
            val byHeight = 100f * maxHeight / bounds.height().coerceAtLeast(1)
            paint.textSize = min(byWidth, byHeight)
            paint.setShadowLayer(paint.textSize * 0.08f, 0f, paint.textSize * 0.02f, Color.argb(110, 0, 0, 0))
        }
    }
}
