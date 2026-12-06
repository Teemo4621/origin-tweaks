package dev.origintweaks.origin_tweaks

import android.content.Context
import android.content.res.AssetManager
import android.graphics.Typeface

/** One placed widget's look. Stored per appWidgetId. */
data class WidgetStyle(
    val style: String,
    val font: String = DEFAULT_FONT,
    val accent: Int = ORANGE,
    val showDate: Boolean = true,
) {
    fun encode() = "style=$style;font=$font;accent=$accent;date=${if (showDate) 1 else 0}"

    fun toMap() = mapOf("style" to style, "font" to font, "accent" to accent, "showDate" to showDate)

    companion object {
        const val DEFAULT_FONT = "anton"
        const val ORANGE = 0xFFFF9F0A.toInt()

        fun decode(text: String?, fallback: WidgetStyle): WidgetStyle {
            val values = text?.split(';')?.mapNotNull { part ->
                part.split('=', limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] }
            }?.toMap() ?: return fallback
            return WidgetStyle(
                style = values["style"] ?: fallback.style,
                font = values["font"]?.takeIf { it in WidgetFonts.IDS } ?: fallback.font,
                accent = values["accent"]?.toIntOrNull() ?: fallback.accent,
                showDate = values["date"]?.let { it == "1" } ?: fallback.showDate,
            )
        }

        fun fromMap(map: Map<*, *>?, fallback: WidgetStyle) = WidgetStyle(
            style = map?.get("style") as? String ?: fallback.style,
            font = (map?.get("font") as? String)?.takeIf { it in WidgetFonts.IDS } ?: fallback.font,
            accent = (map?.get("accent") as? Number)?.toInt() ?: fallback.accent,
            showDate = map?.get("showDate") as? Boolean ?: fallback.showDate,
        )
    }
}

object WidgetStore {
    private const val PREFS = "origin_widgets"

    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun get(context: Context, id: Int, fallback: WidgetStyle) =
        WidgetStyle.decode(prefs(context).getString("w$id", null), fallback)

    fun set(context: Context, id: Int, style: WidgetStyle) = prefs(context).edit().putString("w$id", style.encode()).apply()

    fun remove(context: Context, id: Int) = prefs(context).edit().remove("w$id").apply()
}

/**
 * Bundled OFL fonts, loaded from the Flutter asset bundle. Launchers ignore app font resources
 * in RemoteViews and draw with the phone's system font, so widget text is drawn into bitmaps.
 */
object WidgetFonts {
    private class Font(val file: String, val weight: Int? = null)

    private val FONTS = linkedMapOf(
        "anton" to Font("widget_fonts/Anton-Regular.ttf"),
        "bebas" to Font("widget_fonts/BebasNeue-Regular.ttf"),
        "kanitThin" to Font("widget_fonts/Kanit-Thin.ttf"),
        "kanitLight" to Font("widget_fonts/Kanit-Light.ttf"),
        "kanitBold" to Font("widget_fonts/Kanit-SemiBold.ttf"),
        "outfit" to Font("widget_fonts/Outfit.ttf", 200),
        "playfair" to Font("widget_fonts/PlayfairDisplay.ttf", 600),
        "bai" to Font("fonts/BaiJamjuree-Bold.ttf"),
        "mono" to Font("fonts/IBMPlexMono-Medium.ttf"),
    )
    val IDS: Set<String> = FONTS.keys

    private val cache = HashMap<String, Typeface>()

    fun get(assets: AssetManager, id: String): Typeface = synchronized(cache) {
        cache.getOrPut(id) { load(assets, FONTS[id] ?: FONTS.getValue(WidgetStyle.DEFAULT_FONT)) }
    }

    /** Labels, dates, song titles: Thai-capable. */
    fun text(assets: AssetManager, bold: Boolean = false): Typeface = synchronized(cache) {
        cache.getOrPut(if (bold) "_textBold" else "_text") {
            load(assets, Font(if (bold) "fonts/IBMPlexSansThai-SemiBold.ttf" else "fonts/IBMPlexSansThai-Medium.ttf"))
        }
    }

    private fun load(assets: AssetManager, font: Font): Typeface = runCatching {
        val builder = Typeface.Builder(assets, "flutter_assets/assets/${font.file}")
        font.weight?.let { builder.setFontVariationSettings("'wght' $it") }
        builder.build()
    }.getOrNull() ?: Typeface.DEFAULT
}
