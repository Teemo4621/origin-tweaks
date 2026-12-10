package dev.origintweaks.origin_tweaks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AutomationRulesTest {
    private val rule = AutoRule(id = "a", trigger = "charger")

    @Test
    fun noConditionsAlwaysAllows() {
        assertTrue(rule.allows(weekday = 6, minute = 0, charging = false))
    }

    @Test
    fun weekdaysAndCharging() {
        val weekdays = rule.copy(days = 0b0011111, onlyCharging = true)
        assertTrue(weekdays.allows(weekday = 0, minute = 600, charging = true))
        assertFalse(weekdays.allows(weekday = 5, minute = 600, charging = true))
        assertFalse(weekdays.allows(weekday = 0, minute = 600, charging = false))
    }

    @Test
    fun timeWindowIncludingOvernight() {
        val day = rule.copy(from = 8 * 60, to = 18 * 60)
        assertTrue(day.allows(0, 8 * 60, false))
        assertFalse(day.allows(0, 18 * 60, false))
        val night = rule.copy(from = 22 * 60, to = 6 * 60)
        assertTrue(night.allows(0, 23 * 60, false))
        assertTrue(night.allows(0, 5 * 60, false))
        assertFalse(night.allows(0, 12 * 60, false))
    }

    @Test
    fun parsesShellWifiOutput() {
        assertEquals("PP_wifi-5G", ShellUserService.parseSsid("Wifi is enabled\nWifi is connected to \"PP_wifi-5G\"\n"))
        assertNull(ShellUserService.parseSsid("Wifi is disabled"))
        val table = """
            Network Id      SSID                         Security type
            0               .@ TrueMove H                 wpa2-enterprise
            0               .@ TrueMove H                 wpa3 enterprise^
            3               Home                         wpa2-psk
        """.trimIndent()
        assertEquals(listOf(".@ TrueMove H", "Home"), ShellUserService.parseNetworks(table))
    }
}
