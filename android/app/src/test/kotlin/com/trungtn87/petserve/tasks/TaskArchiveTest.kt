package com.trungtn87.petserve.tasks

import android.app.Application
import com.trungtn87.petserve.alarm.AlarmScheduler
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class TaskArchiveTest {
    private val app get() = RuntimeEnvironment.getApplication()

    @After fun close() = TaskDatabase.resetForTests()

    @Test fun alarmsStayOffAndExistingRecordsAreNeverReplaced() {
        val scheduler = AlarmScheduler(app)
        val row = JSONObject().put("id","sample").put("time_hhmm","07:30")
            .put("repeat_days", JSONArray("[1,5]")).put("triggerAtMillis",2000000000000L)
            .put("label","Mẫu").put("enabled",true).put("englishMission",false)
        assertTrue(runCatching { scheduler.importDisabled(JSONArray().put(row).put(row)) }.isFailure)
        assertTrue(scheduler.alarms().isEmpty())
        scheduler.importDisabled(JSONArray().put(row))
        val restored = scheduler.portableAlarms().single()
        assertFalse(restored.getBoolean("enabled"))
        assertFalse(restored.getBoolean("englishMission"))
        assertEquals("[1,5]", restored.getJSONArray("repeat_days").toString())
        assertEquals("Mẫu", restored.getString("label"))
        assertTrue(runCatching { scheduler.importDisabled(JSONArray().put(row)) }.isFailure)
    }

    @Test fun oldTasksCannotBeOverwrittenBeforeMigration() {
        val tasks = TaskReminders(app)
        val empty = tasks.memorySnapshot()
        val old = app.getSharedPreferences("personal_reminders", 0)
        old.edit().putString("sample", """{"title":"Mẫu","at":2000000000000}""").commit()
        assertTrue(runCatching { tasks.memorySnapshot() }.isFailure)
        assertTrue(runCatching { tasks.restoreMemory(empty) }.isFailure)
        assertTrue(old.contains("sample"))
        assertTrue(TaskArchive.read(TaskDatabase.getInstance(app).writableDatabase).getValue("tasks").isEmpty())
    }

    @Test fun calendarRoundTripAndRollback() {
        val db = TaskDatabase.getInstance(app).writableDatabase
        db.execSQL("""INSERT INTO tasks (id,title,note,due_at,source,created_at,updated_at)
            VALUES ('a','Mẫu','Ghi chú',2000000000000,'manual',1,2)""")
        db.execSQL("""INSERT INTO reminders (id,task_id,rule,local_time,zone,rule_day,rule_month,leap_march,calendar,ring,next_at)
            VALUES ('a','a','yearly','07:00','Asia/Ho_Chi_Minh',10,2,0,'lunar',1,2000000000000)""")
        db.execSQL("INSERT INTO occurrences(reminder_id,scheduled_at,fire_at,status) VALUES ('a',1000,1000,'done')")
        val data = TaskArchive.read(db)
        assertFalse(data.getValue("occurrences").single().containsKey("ring_until"))
        assertTrue(runCatching { TaskArchive.restore(db, data) }.isFailure)
        for (table in listOf("occurrences", "reminders", "tasks")) db.delete(table, null, null)
        val wrong = data.getValue("reminders").single() + ("rule_day" to 31)
        assertTrue(runCatching { TaskArchive.restore(db, data + ("reminders" to listOf(wrong))) }.isFailure)
        assertTrue(TaskArchive.read(db).getValue("tasks").isEmpty())
        TaskArchive.restore(db, data)
        assertEquals(data, TaskArchive.read(db))
    }
}
