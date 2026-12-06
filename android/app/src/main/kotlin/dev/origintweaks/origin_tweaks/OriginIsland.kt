package dev.origintweaks.origin_tweaks

import android.app.NotificationManager
import android.app.PendingIntent
import android.graphics.drawable.Icon
import android.os.Bundle

/**
 * vivo OriginIsland ("Super Island") payloads. Unknown extras are ignored by non-vivo ROMs, so
 * these degrade to plain notifications.
 *
 * Verified on OriginOS 17 (I2501) against SystemUI and SystemUIPlugin (com.vivo.island):
 * - [idle] uses the island-only format vivo's own islands use (LowPowerIsland,
 *   VivoSensitiveNotificationUtils): `islandNotify` + `showNotify=false`, no shade card. It is
 *   only drawn when posted on a foreground-service notification;
 * - leftTemplate 1 = icon (+ text), 2 = text only. Non-system apps' icons get a forced frame
 *   (AtomMainIslandLeftTemplate.updateSizeAndPadding), so 2 is the only frameless form;
 * - an app gets one island at a time, and an update to a shown island is not redrawn, only a
 *   fresh post is;
 * - the outer outline is drawn for every island, vivo's own included.
 */
object OriginIsland {
    private const val SCENE = "TRAIN"
    private const val RIGHT_CAPSULE = 6

    /**
     * An empty pill that stays until removed. A left icon is required even though the
     * text-only template (2) never shows it, and the text must be non-empty.
     */
    fun idle(requiredIcon: Icon, invisibleText: String, click: PendingIntent) = Bundle().apply {
        putBoolean("notification.superx.islandNotify", true)
        putBoolean("notification.superx.showNotify", false)
        putInt("notification.superx.operation", 0)
        putBoolean("notification.superx.sound", false)
        putBundle("notification.superx.island", Bundle().apply {
            putInt("island.superx.leftTemplate", 2)
            putInt("island.superx.rightTemplate", 4)
            putBundle("island.superx.leftInfo", Bundle().apply {
                putParcelable("island.superx.leftInfo.icon", requiredIcon)
                putCharSequence("island.superx.leftInfo.content", invisibleText)
            })
            putBundle("island.superx.rightInfo", Bundle())
            putInt("island.superx.showTime", -1)
            putBoolean("island.superx.forceShow", true)
            putInt("island.superx.islandClick", 0)
            putParcelable("island.superx.clickResp", click)
        })
    }

    /**
     * The older superx format (CunnyPlayground's sender) for alerts: the island-only format is
     * only drawn on a foreground-service notification, this one on any. It also draws a shade
     * card, which lives only as long as the alert.
     */
    fun alert(left: String, right: String, icon: Icon, color: Int, click: PendingIntent) = Bundle().apply {
        putInt("notification.superx.operation", 0)
        putBoolean("notification.superx.showNotify", true)
        putInt("notification.superx.template", 1)
        putString("notification.superx.scene", SCENE)
        putInt("notification.superx.changedRecord", 0)
        // CunnyPlayground sends this and OriginOS 17 requires it; originos-toolkit dropped it.
        putParcelable("notification.superx.clickResp", click)
        putBundle("notification.superx.baseInfos", Bundle().apply {
            putCharSequence("notification.superx.baseInfos.title", left)
            putCharSequence("notification.superx.baseInfos.content", right)
            putParcelable("notification.superx.baseInfos.icon", icon)
        })
        putBundle("notification.superx.capsule", Bundle().apply {
            putInt("notification.superx.capsule.state", 1)
            putCharSequence("notification.superx.capsule.content", left)
            putParcelable("notification.superx.capsule.icon", icon)
        })
        putBundle("notification.superx.infos", Bundle().apply {
            putString("notification.superx.infos.describe", left)
            putString("notification.superx.infos.coreInfo", right)
            putParcelable("notification.superx.infos.image", icon)
        })
        putBundle("notification.superx.shortInfos", Bundle().apply {
            putString("notification.superx.shortInfos.describeShort", left)
            putString("notification.superx.shortInfos.coreInfoShort", right)
            putParcelable("notification.superx.shortInfos.image", icon)
        })
        putBundle("notification.superx.island", Bundle().apply {
            putInt("island.superx.leftTemplate", 1)
            putInt("island.superx.rightTemplate", RIGHT_CAPSULE)
            putBundle("island.superx.leftInfo", Bundle().apply {
                putString("island.superx.leftInfo.content", left)
                putParcelable("island.superx.leftInfo.icon", icon)
            })
            putBundle("island.superx.rightInfo", Bundle().apply {
                putString("island.superx.rightInfo.capsuleContent", right)
                putInt("island.superx.rightInfo.capsuleBgColor", color)
            })
        })
    }

    /** Graceful unmount, posted once before the cancel. */
    fun endExtras() = Bundle().apply { putInt("notification.superx.operation", 2) }

    /** vivo's own apps register the scene through this hidden method; absent elsewhere. */
    fun registerScene(manager: NotificationManager, packageName: String) {
        runCatching {
            manager.javaClass.getMethod(
                "setSuperXInfosSceneList",
                MutableList::class.java, MutableList::class.java, MutableList::class.java, MutableList::class.java,
            ).invoke(manager, arrayListOf(SCENE), arrayListOf("true"), arrayListOf(packageName), arrayListOf("true"))
        }
    }

    // iOS system colors (dark appearance).
    const val TEAL = 0xFF64D2FF.toInt()
    const val RED = 0xFFFF453A.toInt()
    const val ORANGE = 0xFFFF9F0A.toInt()
    const val GREEN = 0xFF30D158.toInt()
    const val BLUE = 0xFF0A84FF.toInt()
    const val INDIGO = 0xFF5E5CE6.toInt()
    const val GRAY = 0xFF8E8E93.toInt()
}
