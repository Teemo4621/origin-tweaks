package dev.origintweaks.origin_tweaks

import android.os.ParcelFileDescriptor
import android.util.Log
import java.util.concurrent.TimeUnit
import kotlin.system.exitProcess

class ShellUserService : IShellService.Stub() {
    override fun destroy() {
        exitProcess(0)
    }

    override fun grantSecureSettings(packageName: String?): Boolean {
        if (!isValidPackage(packageName)) return false
        return run(PM, "grant", packageName!!, "android.permission.WRITE_SECURE_SETTINGS") != null
    }

    override fun installHelper(apk: ParcelFileDescriptor?, size: Long): String? {
        if (apk == null || size <= 0) return null
        return try {
            val process = ProcessBuilder(
                PM, "install", "-r", "-t", "--bypass-low-target-sdk-block", "-S", size.toString(),
            ).redirectErrorStream(true).start()
            ParcelFileDescriptor.AutoCloseInputStream(apk).use { input ->
                process.outputStream.use { input.copyTo(it) }
            }
            val output = process.inputStream.bufferedReader().use { it.readText() }.trim()
            if (!process.waitFor(60, TimeUnit.SECONDS)) {
                process.destroy()
                return null
            }
            Log.i(TAG, "pm install: $output")
            output
        } catch (e: Exception) {
            Log.w(TAG, "installHelper failed", e)
            null
        }
    }

    override fun grantUsageStats(packageName: String?): Boolean {
        if (!isValidPackage(packageName)) return false
        return run(APPOPS, "set", packageName!!, "GET_USAGE_STATS", "allow") != null
    }

    override fun whitelistDoze(packageName: String?): Boolean {
        if (!isValidPackage(packageName)) return false
        return run(CMD, "deviceidle", "whitelist", "+$packageName") != null
    }

    override fun allowNotificationListener(component: String?): Boolean {
        if (component == null || component.count { it == '/' } != 1 || !isValidPackage(component.substringBefore('/'))) return false
        return run(CMD, "notification", "allow_listener", component) != null
    }

    override fun startActivity(component: String?): Boolean {
        if (component == null || component.count { it == '/' } != 1 || !isValidPackage(component.substringBefore('/'))) return false
        if (!CLASS_PATTERN.matches(component.substringAfter('/'))) return false
        return run(AM, "start", "-n", component) != null
    }

    override fun setSwitch(what: String?, on: Boolean): Boolean {
        val command = SWITCHES[what]?.invoke(on) ?: return false
        return run(*command) != null
    }

    override fun setBrightness(percent: Int): Boolean {
        if (percent !in 0..100) return false
        return run(CMD, "display", "set-brightness", percent.toString(), "--unit", "percentage") != null
    }

    override fun getBrightness(): Int =
        run(CMD, "display", "get-brightness", "--unit", "percentage")?.toFloatOrNull()?.let { Math.round(it) } ?: -1

    override fun forceStop(packageName: String?): Boolean {
        if (!isValidPackage(packageName)) return false
        return run(AM, "force-stop", packageName!!) != null
    }

    override fun setVolume(stream: Int, index: Int): Boolean {
        if (stream !in 0..10 || index !in 0..100) return false
        return run(CMD, "audio", "set-volume", stream.toString(), index.toString()) != null
    }

    override fun wifiSsid(): String? = run(CMD, "wifi", "status")?.let(::parseSsid)

    override fun wifiNetworks(): List<String> = run(CMD, "wifi", "list-networks")?.let(::parseNetworks).orEmpty()


    override fun setFixedPerformance(enabled: Boolean): String? =
        run(CMD, "power", "set-fixed-performance-mode-enabled", enabled.toString())

    private fun run(vararg command: String): String? = try {
        val process = ProcessBuilder(*command).redirectErrorStream(true).start()
        val output = process.inputStream.bufferedReader().use { it.readText() }.trim()
        if (!process.waitFor(10, TimeUnit.SECONDS)) {
            process.destroy()
            Log.w(TAG, "timeout: ${command.joinToString(" ")}")
            null
        } else if (process.exitValue() != 0) {
            Log.w(TAG, "exit ${process.exitValue()}: ${command.joinToString(" ")} -> $output")
            null
        } else {
            output
        }
    } catch (e: Exception) {
        Log.w(TAG, "failed: ${command.joinToString(" ")}", e)
        null
    }

    companion object {
        private const val TAG = "OriginTweaksShell"
        private const val PM = "/system/bin/pm"
        private const val APPOPS = "/system/bin/appops"
        private const val CMD = "/system/bin/cmd"
        private const val AM = "/system/bin/am"
        private val CLASS_PATTERN = Regex("""^\.?[A-Za-z0-9_$]+(\.[A-Za-z0-9_$]+)*$""")
        private val PACKAGE_PATTERN = Regex("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)+$")

        fun isValidPackage(name: String?): Boolean = name != null && PACKAGE_PATTERN.matches(name)

        /** The only system switches the app may flip; nothing else reaches the shell. */
        val SWITCHES: Map<String, (Boolean) -> Array<String>> = mapOf(
            "wifi" to { on -> arrayOf(CMD, "wifi", "set-wifi-enabled", if (on) "enabled" else "disabled") },
            "bluetooth" to { on -> arrayOf(CMD, "bluetooth_manager", if (on) "enable" else "disable") },
            "data" to { on -> arrayOf("/system/bin/svc", "data", if (on) "enable" else "disable") },
            "airplane" to { on -> arrayOf(CMD, "connectivity", "airplane-mode", if (on) "enable" else "disable") },
            "darkMode" to { on -> arrayOf(CMD, "uimode", "night", if (on) "yes" else "no") },
            "batterySaver" to { on -> arrayOf(CMD, "power", "set-mode", if (on) "1" else "0") },
            "dnd" to { on -> arrayOf(CMD, "notification", "set_dnd", if (on) "priority" else "off") },
        )

        private val SSID_PATTERN = Regex("""connected to "(.*)"""")
        private val NETWORK_ROW = Regex("""^\d+\s+(.+?)\s{2,}\S.*$""")

        fun parseSsid(status: String): String? = SSID_PATTERN.find(status)?.groupValues?.get(1)?.ifEmpty { null }

        fun parseNetworks(table: String): List<String> =
            table.lines().mapNotNull { NETWORK_ROW.find(it.trim())?.groupValues?.get(1) }.distinct()
    }
}
