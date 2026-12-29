package com.trungtn87.petserve.alarm

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.os.*
import android.view.*
import android.widget.*
import java.lang.ref.WeakReference

class RingActivity : Activity() {
    companion object {
        private var screen: WeakReference<RingActivity>? = null
        fun refresh() { screen?.get()?.render() }
        fun close() { screen?.get()?.finish() }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val tick = Runnable { render() }
    private val gold = Color.rgb(230, 184, 0)
    private val dark = Color.rgb(17, 19, 21)
    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
    private fun font(name: String) = runCatching {
        Typeface.createFromAsset(assets, "flutter_assets/assets/fonts/BeVietnamPro-$name.ttf")
    }.getOrDefault(Typeface.DEFAULT)
    private val bold by lazy { font("Bold") }
    private val regular by lazy { font("Regular") }
    private lateinit var body: LinearLayout
    private lateinit var time: TextView
    private lateinit var elapsed: TextView
    private var restingId: String? = null
    private lateinit var detail: TextView
    private var previous: Pair<Long, Int>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        screen = WeakReference(this)
        volumeControlStream = AudioManager.STREAM_ALARM
        @Suppress("DEPRECATION")
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(22), dp(48), dp(22), dp(48))
        }
        setContentView(ScrollView(this).apply {
            setBackgroundColor(dark)
            isFillViewport = true
            addView(body)
        })
        render()
    }

    private fun label(value: String, size: Int, tint: Int = Color.WHITE) = TextView(this).apply {
        text = value
        gravity = Gravity.CENTER
        textSize = size.toFloat()
        typeface = if (size >= 20) bold else regular
        setTextColor(tint)
        setPadding(0, dp(6), 0, dp(6))
    }

    private fun render() {
        handler.removeCallbacks(tick)
        if (isFinishing) return
        val list = RingService.items(this)
        val rest = restingId?.let { id ->
            Countdown(this).current()?.takeIf { it.id == id && it.resting && !it.paused }
        }
        val item = list.firstOrNull() ?: rest?.let { RingItem(it.id, 0, it.heading, "", it.wall, it) }
        if (item == null || AlarmForegroundService.hasAlarm(AlarmScheduler(this))) { finish(); return }
        if (previous != (item.until to list.size)) {
            restingId = item.timer?.takeIf { it.resting }?.id
            previous = item.until to list.size
            body.removeAllViews()
            time = label("", 18, Color.LTGRAY)
            body.addView(time)
            val rings = FrameLayout(this)
            for (n in 0..2) rings.addView(View(this).apply {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setStroke(dp(if (n == 2) 4 else 2), if (n == 2) gold else Color.rgb(89, 71, 0))
                }
            }, FrameLayout.LayoutParams(-1, -1).apply { val m = dp(n * 18); setMargins(m,m,m,m) })
            val center = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER }
            if (item.timer == null) center.addView(ImageView(this).apply {
                setImageResource(android.R.drawable.ic_popup_reminder)
                setColorFilter(gold)
            }, dp(90), dp(90)) else center.addView(label(item.title, 28))
            elapsed = label("", 17, gold)
            center.addView(elapsed)
            rings.addView(center)
            val size = minOf(dp(292), resources.displayMetrics.widthPixels - dp(44))
            body.addView(rings, size, size)
            detail = label(item.detail, 21).apply { maxLines = 3 }
            body.addView(detail)
            if (item.note.isNotBlank()) body.addView(label(item.note, 16, Color.LTGRAY).apply { maxLines = 2 })
            if (list.size > 1) body.addView(label("Còn ${list.size - 1} mục nữa", 16))
            item.buttons().forEachIndexed { i, (title, op) ->
                body.addView(Button(this).apply {
                    text = when {
                        i == 0 -> title.uppercase()
                        item.timer?.ringing == false -> "Hủy các lượt còn lại"
                        else -> title
                    }
                    if (list.isEmpty() && i == 0) visibility = View.GONE
                    isAllCaps = false
                    typeface = bold
                    textSize = if (i == 0) 19f else 16f
                    minHeight = dp(if (i == 0) 68 else 56)
                    setTextColor(if (i == 0) dark else Color.WHITE)
                    background = GradientDrawable().apply {
                        cornerRadius = dp(48).toFloat()
                        if (i == 0) setColor(gold) else setStroke(dp(1), Color.GRAY)
                    }
                    setOnClickListener {
                        runCatching { item.handle(this@RingActivity, op) }
                            .onFailure { Toast.makeText(context, "Chưa hẹn lại được.", Toast.LENGTH_SHORT).show() }
                        render()
                    }
                }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(if (i == 0) 40 else 14) })
            }
            if (item.timer == null) body.addView(label("Chỉ tắt chuông", 16, Color.LTGRAY).apply {
                minimumHeight = dp(52)
                setOnClickListener { item.handle(this@RingActivity, "silence"); render() }
            })
        }
        val now = System.currentTimeMillis()
        time.text = clock(now)
        val s = (now - item.at).coerceAtLeast(0) / 1000
        elapsed.text = "quá %02d:%02d".format(s / 60, s % 60)
        if (item.timer == null) elapsed.visibility = View.GONE
        if (item.timer?.ringing == false) {
            val t = item.timer
            val left = (t.left + 999) / 1000
            elapsed.text = if (t.resting) "Sắp vào lượt ${t.round + 1}" else ""
            val name = if (t.resting) "Nghỉ" else "Lượt ${t.round} đang chạy"
            detail.text = "$name, còn %02d:%02d".format(left / 60, left % 60)
            if (t.resting) detail.setTextColor(Color.rgb(91,200,175))
        }
        handler.postDelayed(tick, 500)
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        if (screen?.get() === this) screen = null
        super.onDestroy()
    }
}
