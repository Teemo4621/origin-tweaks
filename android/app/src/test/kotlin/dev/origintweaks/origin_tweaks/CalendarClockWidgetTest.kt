package dev.origintweaks.origin_tweaks

import java.util.Calendar
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Test

class CalendarClockWidgetTest {
    private fun day(year: Int, month: Int, day: Int, firstDay: Int) = Calendar.getInstance(Locale.US).apply {
        clear()
        firstDayOfWeek = firstDay
        set(year, month, day)
    }

    @Test
    fun december2026StartsOnTuesdayWithSundayFirst() {
        val rows = CalendarClockWidget.monthRows(day(2026, Calendar.DECEMBER, 2, Calendar.SUNDAY))
        assertEquals(R.layout.widget_calendar_weekday, rows[0][0].second)
        Locale.setDefault(Locale.US)
        assertEquals(listOf("S", "M", "T", "W", "T", "F", "S"), CalendarClockWidget.monthRows(day(2026, Calendar.DECEMBER, 2, Calendar.SUNDAY))[0].map { it.first })
        assertEquals(listOf("", "", "1", "2", "3", "4", "5"), rows[1].map { it.first })
        assertEquals(R.layout.widget_calendar_today, rows[1][3].second)
        assertEquals("31", rows.last().last { it.first.isNotEmpty() }.first)
        rows.forEach { assertEquals(7, it.size) }
    }

    @Test
    fun mondayFirstShiftsTheLeadingBlanks() {
        val rows = CalendarClockWidget.monthRows(day(2026, Calendar.DECEMBER, 31, Calendar.MONDAY))
        assertEquals(listOf("", "1", "2", "3", "4", "5", "6"), rows[1].map { it.first })
        assertEquals(1, rows.flatten().count { it.second == R.layout.widget_calendar_today })
    }
}
