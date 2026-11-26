package ai.venice.swarmgrid

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.*
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import java.io.File
import java.util.Calendar

// ============ NEW MODERN COLOR PALETTE ============
private val BG = 0xFF0D0F15.toInt()        // Background - slightly warmer dark
private val SURF = 0xFF1A1D24.toInt()      // Surfaces - cards/panels
private val CARD = 0xFF252933.toInt()      // Cards - slightly lighter
private val ACCENT = 0xFF00D4AA.toInt()    // Accent - vibrant cyan
private val ONACCENT = 0xFF050E11.toInt()  // On accent text - almost white
private val TXT = 0xFFE8EAED.toInt()       // Primary text - near white
private val TXT2 = 0xFF6B7280.toInt()      // Secondary text - muted
private val OKC = 0xFF10B981.toInt()       // OK/green
private val WARNC = 0xFFFF9F43.toInt()     // Warning/orange
private val ERRC = 0xFFEF4444.toInt()      // Error - red
private val BORD = 0xFF374151.toInt()      // Borders - border gray

// ============ NEW TYPOGRAPHY SIZES ============
private constval DP10 = 10
private constval DP12 = 12
private constval DP14 = 14
private constval DP16 = 16
private constval DP18 = 18
private constval DP20 = 20
private constval DP24 = 24
private constval DP28 = 28
private constval DP32 = 32
private constval DP36 = 36
private constval DP40 = 40

class MainActivity : AppCompatActivity() {

    private lateinit var pages: FrameLayout
    private lateinit var navBar: LinearLayout
    private lateinit var headerStatus: TextView
    private lateinit var headerMeta: TextView
    private lateinit var home: LinearLayout
    private lateinit var linksPage: LinearLayout
    private lateinit var actPage: LinearLayout
    private lateinit var setPage: LinearLayout
    private lateinit var aboutPage: LinearLayout
    private lateinit var engineState: TextView
    private lateinit var engineSub: TextView
    private lateinit var startBtn: LinearLayout
    private lateinit var pauseBtn: LinearLayout
    private lateinit var stopBtn: LinearLayout
    private lateinit var cpuVal: TextView
    private lateinit var ramVal: TextView
    private lateinit var netVal: TextView
    private lateinit var cpuSpark: Spark
    private lateinit var trCount: TextView
    private lateinit var trSub: TextView
    private lateinit var recentBox: LinearLayout
    private lateinit var linkList: LinearLayout
    private lateinit var linkCount: TextView
    private lateinit var actStats: TextView
    private lateinit var actList: LinearLayout
    private lateinit var modeVal: TextView
    private lateinit var instVal: TextView
    private lateinit var parVal: TextView
    private lateinit var proxyField: EditText
    private lateinit var supportField: EditText
    private lateinit var statusCard: LinearLayout
    private lateinit var diagCard: LinearLayout
    private lateinit var diagText: TextView
    private lateinit var amoledRow: LinearLayout

    private var modeSel = 2
    private var instSel = 6
    private var parSel = 2
    private var page = 0
    private var tick = 0
    private var cpuPrevT = 0L
    private var cpuPrevI = 0L
    private var netPrev = 0L
    private var darkAmoled = false
    private val ui = Handler(Looper.getMainLooper())

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    // ============ MODERN BUILDER FUNCTIONS ============

    private fun bg(fill: Int, r: Int = 12, stroke: Int = 0, sw: Int = 0) = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(r).toFloat()
        setColor(fill)
        if (sw > 0) setStroke(dp(sw), stroke)
    }

    private fun bgHeader(fill: Int, r: Int = 20, stroke: Int = 1) = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(r).toFloat()
        setColor(fill)
        if (stroke > 0) setStroke(dp(stroke), bgStrokeColor(stroke))
    }

    private fun bgStrokeColor(alt: Int): Int = when (alt) {
        1 -> 0x55B0BDC3
        else -> 0x556B7280
    }

    private fun text(txt: String, size: Float = sp(14), color: Int = TXT, bold: Boolean = false) =
        TextView(this).apply {
            text = txt
            textSize = size
            setTextColor(color)
            gravity = Gravity.CENTER_VERTICAL
            if (bold) setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL))
        }

    private fun icon(res: Int, tint: Int, size: Int = 20): ImageView =
        ImageView(this).apply {
            setImageResource(res)
            setColorFilter(tint)
            layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        }

    private fun press(v: View) {
        v.setOnTouchListener { x, e ->
            when (e.action) {
                android.view.MotionEvent.ACTION_DOWN -> x.animate().scaleX(0.96f).scaleY(0.96f).setDuration(70).start()
                android.view.MotionEvent.ACTION_UP,
                android.view.MotionEvent.ACTION_CANCEL -> x.animate().scaleX(1f).scaleY(1f).setDuration(110).start()
            }
            false
        }
    }

    private fun primary(label: String, res: Int, onClick: () -> Unit): LinearLayout =
        LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            background = bg(ACCENT, 16)
            layoutParams = LinearLayout.LayoutParams(-1, dp(56)).apply { bottomMargin = dp(10) }
            setPadding(dp(16), 0, dp(16), 0)
            isClickable = true; isFocusable = true
            contentDescription = label
            addView(icon(res, ONACCENT, 20))
            addView(text(("  " + label), 15f, ONACCENT, true))
            press(this)
            setOnClickListener { onClick() }
        }

    private fun secondary(label: String, res: Int, danger: Boolean = false, onClick: () -> Unit): LinearLayout =
        LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            val c = if (danger) ERRC else TXT2
            background = bg(SURF, 14, if (danger) 0x55FF5252 else BORD, 1)
            layoutParams = LinearLayout.LayoutParams(0, dp(50), 1f)
            isClickable = true; isFocusable = true
            contentDescription = label
            addView(icon(res, c, 18))
            addView(text(("  " + label), 13f, c, true))
            press(this)
            setOnClickListener { onClick() }
        }

    private fun miniBtn(label: String, res: Int, tint: Int = TXT2, onClick: () -> Unit): LinearLayout =
        LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            background = bg(CARD, 12, BORD, 1)
            setPadding(dp(12), dp(9), dp(12), dp(9))
            isClickable = true; isFocusable = true
            contentDescription = label
            addView(icon(res, tint, 16))
            addView(text(("  " + label), 12f, tint, true))
            press(this)
            setOnClickListener { onClick() }
        }

    private fun card(pad: Int = 16): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = bg(CARD, 20)
        setPadding(dp(pad), dp(pad), dp(pad), dp(pad))
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(12) }
    }

    private fun label(txt: String) = text(txt, 11f, TXT2, true).apply { letterSpacing = 0.08f }

    private fun statCard(res: Int, caption: String, valRef: (TextView) -> Unit): LinearLayout {
        val c = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = bg(CARD, 18)
            setPadding(dp(14), dp(13), dp(14), dp(13))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(10) }
        }
        c.addView(icon(res, TXT2, 18))
        val v = text("—", 19f, TXT, true).apply { setPadding(0, dp(8), 0, 0) }
        c.addView(v)
        c.addView(text(caption, 10f, TXT2))
        valRef(v)
        return c
    }

    private fun rowItem(title: String, sub: String, trailing: View?, onClick: (() -> Unit)? = null): LinearLayout =
        LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(12), 0, dp(12))
            if (onClick != null) { isClickable = true; setOnClickListener { onClick() } }
            val col = LinearLayout(this@MainActivity).apply { orientation = LinearLayout.VERTICAL }
            col.addText(title, 13f, TXT, true)
            if (sub.isNotBlank()) col.text(sub, 11f, TXT2).apply { setPadding(0, dp(3), 0, 0) }
            addView(col, LinearLayout.LayoutParams(0, -2, 1f))
            if (trailing != null) addView(trailing)
        }

    private fun divider() = View(this).apply {
        setBackgroundColor(BORD)
        layoutParams = LinearLayout.LayoutParams(-1, dp(1))
    }

    private fun switchRow(title: String, sub: String, checked: Boolean, onChange: (Boolean) -> Unit): LinearLayout {
        val sw = Switch(this).apply {
            isChecked = checked
            setOnCheckedChangeListener { _, v -> onChange(v) }
        }
        return rowItem(title, sub, sw)
    }

    private fun sectionTitle(txt: String) = text(txt, 11f, ACCENT, true).apply {
        letterSpacing = 0.1f
        setPadding(dp(4), dp(18), dp(4), dp(6))
    }

    private fun emptyState(msg: String, sub: String): LinearLayout =
        LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(20), dp(34), dp(20), dp(34))
            addView(icon(R.drawable.ic_shield, BORD, 34))
            addText(msg, 14f, TXT, true).apply { setPadding(0, dp(12), 0, 0); gravity = Gravity.CENTER }
            addText(sub, 11f, TXT2).apply { gravity = Gravity.CENTER; setPadding(0, dp(6), 0, 0) }
        }

    private fun confirm(title: String, msg: String, onYes: () -> Unit) {
        AlertDialog.Builder(this).setTitle(title).setMessage(msg)
            .setPositiveButton("Haan") { _, _ -> onYes() }
            .setNegativeButton("Ruko", null).show()
    }

    private fun dir() = Shell.dir(this)
    private fun prefs() = getSharedPreferences("sg", 0)
    private fun maxN() = (Shell.memMb() / 700).coerceIn(2, 16)

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        Shell.install(this)
        window.statusBarColor = BG
        window.navigationBarColor = BG
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(BG)
            setPadding(dp(16), dp(10), dp(16), dp(8))
        }
        root.addView(header())
        pages = FrameLayout(this).apply { layoutParams = LinearLayout.LayoutParams(-1, 0, 1f) }
        home = buildHome()
        linksPage = buildLinks()
        actPage = buildActivity()
        setPage = buildSettings()
        aboutPage = buildAbout()
        for (p in listOf(home, linksPage, actPage, setPage, aboutPage))
            pages.addView(p, FrameLayout.LayoutParams(-1, -2))
        for (p in listOf(linksPage, actPage, setPage, aboutPage)) p.visibility = View.GONE
        root.addView(ScrollView(this).apply { isFillViewport = true; addView(pages) })
        root.addView(buildNav())
        setContentView(root)

        refreshStatus()
        ui.postDelayed(object : Runnable {
            override fun run() { loop(); ui.postDelayed(this, 1000) }
        }, 500)
    }

    private fun header(): LinearLayout {
        val h = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(2), dp(8), dp(2), dp(14))
            background = bgHeader(BG, 20)
        }
        h.addView(ImageView(this).apply {
            setImageResource(R.drawable.ic_hood)
            layoutParams = LinearLayout.LayoutParams(dp(40), dp(40))
        })
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginStart = dp(11) }
        }
        val titleRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        titleRow.addText("SwarmGrid", 20f, TXT, true)
        titleRow.addText("  v3.9", 10f, TXT2).apply {
            background = bg(CARD, 6)
            setPadding(dp(6), dp(2), dp(6), dp(2))
        }
        col.addView(titleRow)
        headerMeta = text("POWER · CONTROL · TRAFFIC", 9f, TXT2)
        col.addView(headerMeta)
        h.addView(col)
        headerStatus = text("CHECK", 10f, TXT2, true).apply {
            background = bg(CARD, 20, BORD, 1)
            setPadding(dp(10), dp(5), dp(10), dp(5))
        }
        h.addView(headerStatus)
        h.addView(View(this).apply { layoutParams = LinearLayout.LayoutParams(dp(8), 1) })
        val gear = FrameLayout(this).apply {
            background = bg(CARD, 20, BORD, 1)
            layoutParams = LinearLayout.LayoutParams(dp(38), dp(38))
            isClickable = true
            contentDescription = "Settings"
            setOnClickListener { go(3) }
            addView(icon(R.drawable.ic_settings, TXT, 18).apply {
                layoutParams = FrameLayout.LayoutParams(dp(18), dp(18), Gravity.CENTER)
            })
        }
        h.addView(gear)
        return h
    }

    private fun buildHome(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        statusCard = card(14)
        val sh = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        sh.addIcon(R.drawable.ic_shield, ACCENT).text("  SYSTEM STATUS", 11f, ACCENT, true).apply { letterSpacing = 0.08f }
        statusCard.addView(sh)
        statusCard.addText("check chal raha hai...", 12f, TXT2).apply { setPadding(0, dp(8), 0, 0) }
        p.addView(statusCard)

        diagCard = card(14)
        diagCard.visibility = View.GONE
        val dh = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        dh.addView("⚠".textColor(WARNC), 15f)
        diagText = text("", 12f, WARNC).apply { setPadding(dp(8), 0, 0, 0); maxLines = 3 }
        diagText.maxLines = 3
        dh.addView(diagText)
        diagCard.addView(dh)
        p.addView(diagCard)

        val eng = card()
        engineState = text("STOPPED", 26f, TXT2, true)
        eng.addView(engineState)
        engineSub = text("engine band hai", 12f, TXT2).apply { setPadding(0, dp(4), 0, dp(14)) }
        eng.addView(engineSub)
        startBtn = primary("START ENGINE", R.drawable.ic_play) { startEngine() }
        eng.addView(startBtn)
        val ctl = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        pauseBtn = secondary("PAUSE", R.drawable.ic_pause) { togglePause() }
        pauseBtn.layoutParams = LinearLayout.LayoutParams(0, dp(50), 1f).apply { marginEnd = dp(10) }
        ctl.addView(pauseBtn)
        stopBtn = secondary("STOP", R.drawable.ic_stop, true) { stopEngine() }
        ctl.addView(stopBtn)
        eng.addView(ctl)
        p.addView(eng)

        val statsRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        statsRow.addStatCard(R.drawable.ic_cpu, "CPU") { cpuVal = it }
        statsRow.addStatCard(R.drawable.ic_ram, "RAM") { ramVal = it }
        statsRow.addStatCard(R.drawable.ic_net, "NET") { netVal = it }
        p.addView(statsRow)

        val sparkCard = card(14)
        sparkCard.addText("CPU · 40s", 11f)
        cpuSpark = Spark(this, ACCENT)
        cpuSpark.layoutParams = LinearLayout.LayoutParams(-1, dp(52)).apply { topMargin = dp(8) }
        sparkCard.addView(cpuSpark)
        p.addView(sparkCard)

        val tr = card()
        tr.addText("TRAFFIC TODAY", 11f)
        trCount = text("0", 32f, TXT, true).apply { setPadding(0, dp(6), 0, 0) }
        tr.addView(trCount)
        trSub = text("sessions · —", 11f, TXT2).apply { setPadding(0, dp(4), 0, 0) }
        tr.addView(trSub)
        p.addView(tr)

        val rec = card()
        rec.addText("RECENT ACTIVITY", 11f)
        recentBox = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(0, dp(10), 0, 0) }
        rec.addView(recentBox)
        p.addView(rec)
        return p
    }

    // Extension functions for cleaner code
    private inline fun LinearLayout.addText(txt: String, size: Float, color: Int, bold: Boolean) {
        addView(text(txt, size, color, bold))
    }

    private inline fun LinearLayout.addIcon(res: Int, tint: Int): ImageView {
        val iv = icon(res, tint)
        addView(iv)
        return iv
    }

    private fun linkLines(): MutableList<String> {
        val f = File(dir(), "links.txt")
        return if (!f.exists()) mutableListOf()
        else f.readLines().map { it.trim() }.filter { it.isNotEmpty() }.toMutableList()
    }

    private fun saveLinks(l: List<String>) {
        File(dir(), "links.txt").writeText(l.joinToString("\n"))
        renderLinks()
    }

    private fun typeOf(raw: String): String = when {
        raw.startsWith("L|") -> "SHORTENER"
        raw.startsWith("S|") -> "SMARTLINK"
        raw.startsWith("D|") -> "DIRECT"
        else -> "SITE"
    }

    private fun urlOf(raw: String) =
        if (raw.length > 2 && raw[1] == '|') raw.substring(2).trim() else raw

    private fun linkCard(raw: String, idx: Int): LinearLayout = card(14).apply {
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) }
        val top = LinearLayout(this@MainActivity).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        val kind = typeOf(raw)
        val tint = when (kind) {
            "SHORTENER" -> WARNC
            "SMARTLINK" -> OKC
            "DIRECT" -> ACCENT
            else -> TXT2
        }
        top.addText(kind, 9f, tint, true).apply {
            background = bg(CARD, 6, tint, 1)
            setPadding(dp(7), dp(3), dp(7), dp(3))
            letterSpacing = 0.1f
        }
        top.addView(View(this@MainActivity).apply { layoutParams = LinearLayout.LayoutParams(0, 1, 1f) })
        top.addMiniBtn("", R.drawable.ic_copy) { copy(urlOf(raw)) }
        top.addView(View(this@MainActivity).apply { layoutParams = LinearLayout.LayoutParams(dp(6), 1) })
        top.addMiniBtn("", R.drawable.ic_edit) { editLink(idx) }
        top.addView(View(this@MainActivity).apply { layoutParams = LinearLayout.LayoutParams(dp(6), 1) })
        top.addMiniBtn("", R.drawable.ic_trash, ERRC) { delLink(idx) }
        addView(top)
        addText(urlOf(raw), 12f, TXT).apply { setPadding(0, dp(10), 0, 0); maxLines = 3 }
    }

    private fun buildLinks(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val head = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; layoutParams = LinearLayout.LayoutParams(0, -2, 1f) }
        col.addText("Targets", 22f, TXT, true)
        linkCount = text("0 links", 11f, TXT2).apply { setPadding(0, dp(3), 0, 0) }
        col.addView(linkCount)
        head.addView(col)
        head.addMiniBtn("Add", R.drawable.ic_plus, ACCENT) { addLink() }
        p.addView(head)
        p.addText("Shortener pe L, smartlink pe S, direct pe D, apni site bina prefix.", 11f, TXT2)
            .apply { setPadding(dp(2), dp(12), dp(2), dp(14)) }
        linkList = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        p.addView(linkList)
        renderLinks()
        return p
    }

    private fun renderLinks() {
        if (!::linkList.isInitialized) return
        linkList.removeAllViews()
        val list = linkLines()
        if (::linkCount.isInitialized) linkCount.text = list.size.toString() + " links"
        if (list.isEmpty()) {
            linkList.addEmptyState("Koi link nahi", "Add dabao — site, shortener, smartlink ya direct")
            return
        }
        list.forEachIndexed { i, raw -> linkList.addView(linkCard(raw, i)) }
    }

    private fun linkDialog(title: String, prefill: String, onSave: (String) -> Unit) {
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(8), dp(20), 0)
        }
        val types = arrayOf("SITE", "SHORTENER", "SMARTLINK", "DIRECT")
        val sp = Spinner(this).apply {
            adapter = ArrayAdapter(this@MainActivity, android.R.layout.simple_spinner_dropdown_item, types)
            val k = typeOf(prefill)
            setSelection(when (k) { "SHORTENER" -> 1; "SMARTLINK" -> 2; "DIRECT" -> 3; else -> 0 })
        }
        box.addView(sp)
        val et = EditText(this).apply {
            hint = "https://..."
            inputType = InputType.TYPE_TEXT_VARIATION_URI
            setText(urlOf(prefill))
            setTextColor(TXT); setHintTextColor(TXT2)
        }
        box.addView(et)
        AlertDialog.Builder(this).setTitle(title).setView(box)
            .setPositiveButton("Save") { _, _ ->
                val u = et.text.toString().trim()
                if (u.isBlank()) { toast("URL khali hai"); return@setPositiveButton }
                val pre = when (sp.selectedItemPosition) {
                    1 -> "L|"; 2 -> "S|"; 3 -> "D|"; else -> ""
                }
                onSave(pre + u)
            }
            .setNegativeButton("Cancel", null).show()
    }

    private fun addLink() = linkDialog("Naya link", "") { saveLinks(linkLines() + it) }

    private fun editLink(idx: Int) {
        val list = linkLines()
        if (idx !in list.indices) return
        linkDialog("Link edit", list[idx]) { list[idx] = it; saveLinks(list) }
    }

    private fun delLink(idx: Int) {
        val list = linkLines()
        if (idx !in list.indices) return
        confirm("Link hatao", urlOf(list[idx]), { list.removeAt(idx); saveLinks(list) })
    }

    private fun buildActivity(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val head = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        head.addText("Activity", 22f, TXT, true).apply { layoutParams = LinearLayout.LayoutParams(0, -2, 1f) }
        head.addMiniBtn("Clear", R.drawable.ic_trash, ERRC) {
            confirm("Logs clear", "log.jsonl aur worker logs delete honge.", {
                File(dir(), "log.jsonl").delete()
                dir().listFiles()?.filter { it.name.startsWith("worker_") || it.name == "run.log" }?.forEach { it.delete() }
                refreshActivity()
            })
        }
        p.addView(head)
        val st = card()
        actStats = text("abhi koi session nahi", 12f, TXT2).apply { maxLines = 6 }
        st.addView(actStats)
        p.addView(st)
        actList = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        p.addView(actList)
        return p
    }

    private fun buildSettings(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        p.addText("Settings", 22f, TXT, true).apply { setPadding(dp(2), dp(2), 0, dp(8)) }

        p.addSectionTitle("GENERAL")
        val g = card(4)
        amoledRow = switchRow("Pure black theme", "Surface kaale ho jayenge", darkAmoled) { on ->
            darkAmoled = on
            prefs().edit().putBoolean("amoled", on).apply()
            toast(if (on) "restart app pe lagega" else "band")
        }
        g.addView(amoledRow)
        g.addView(divider())
        g.addText("Language", "en-IN · browser profiles", null) { toast("profiles.js me en-IN fixed hai") }
        g.addView(divider())
        g.addText("Notifications", "channel: SwarmGrid", null) {
            startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
        }
        g.addView(divider())
        g.addText("Battery exemption", "Doze se bachne ke liye zaroori", null) {
            startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:" + packageName)))
        }
        p.addView(g)

        p.addSectionTitle("ENGINE")
        val e = card(4)
        e.addText("Mode", "RUSH = sabse tez, phone garam", null) { pickMode() }
        e.addView(divider())
        e.addText("Instances", "abhi: " + instSel + " · RAM limit: " + maxN(), null) { pickInst() }
        e.addView(divider())
        e.addText("Parallel tabs", if (parSel == 2) "2 (RAM double)" else "1", null) {
            parSel = if (parSel == 2) 1 else 2
            toast("PAR=" + parSel)
            renderSettingsVals()
        }
        e.addView(divider())
        e.addText("Presets", "SAFE / MID / MAX / RUSH", null) { pickPreset() }
        p.addView(e)

        p.addSectionTitle("BROWSER")
        val br = card(4)
        br.addText("Chromium", Shell.run("chromium --version 2>&1 | head -1").trim().ifBlank { "missing" }, null)
        br.addView(divider())
        br.addText("Profiles", "8 device profiles · identity locked", null)
        br.addView(divider())
        br.addText("Clear browser data", "cache + cookies + identity", null) {
            confirm("Browser data clear", "Chromium cache, jar aur identity reset honge. Links rahenge.", {
                Shell.runAsync("rm -rf /data/local/tmp/sg_ud_*")
                dir().listFiles()?.filter { it.name.startsWith("jar_") || it.name.startsWith("ident_") }?.forEach { it.delete() }
                toast("clear ho gaya")
            })
        }
        p.addView(br)

        p.addSectionTitle("NETWORK")
        val n = card(4)
        n.addText("Connection", "mobile data + IPv6 /64 chahiye", null)
        n.addView(divider())
        n.addText("Env check", "root · netns · IPV6", null) {
            go(2)
            actList.removeAllViews()
            actStats.text = Shell.run("bash " + dir().path + "/check_env.sh")
        }
        val pf = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(0, dp(10), 0, dp(6)) }
        pf.addText("PROXY (optional)")
        proxyField = EditText(this).apply {
            hint = "socks5://user:pass@host:port"
            setText(prefs().getString("proxy", "") ?: "")
            setTextColor(TXT); setHintTextColor(TXT2); textSize = 12f
        }
        pf.addView(proxyField)
        pf.addMiniBtn("Save proxy", R.drawable.ic_refresh, ACCENT) {
            prefs().edit().putString("proxy", proxyField.text.toString().trim()).apply()
            toast("save ho gaya")
        }
        n.addView(pf)
        p.addView(n)

        p.addSectionTitle("ADVANCED")
        val a = card(4)
        a.addText("Reset engine", "workers, netns, logs, cookies", null) {
            confirm("RESET", "Sab kuch saaf hoga. Links rahenge.", { resetEngine() })
        }
        a.addView(divider())
        a.addText("Copy Termux setup", "packages install command", null) {
            copy("pkg update -y && pkg install -y nodejs iproute2 gawk x11-repo curl && pkg install -y chromium")
        }
        a.addView(divider())
        a.addText("Support / donation link", "Settings me save karo", null) { pickSupport() }
        a.addView(divider())
        a.addText("About", "version, build, links", null) { go(4) }
        p.addView(a)
        return p
    }

    private fun renderSettingsVals() {
        if (::modeVal.isInitialized) modeVal.text = arrayOf("NORMAL", "TURBO", "BURST", "RUSH")[modeSel]
    }

    private fun pickMode() {
        val m = arrayOf("NORMAL", "TURBO", "BURST", "RUSH")
        AlertDialog.Builder(this).setTitle("Mode")
            .setItems(m) { _, i -> modeSel = i; toast(m[i] + " chuna"); renderSettingsVals() }.show()
    }

    private fun pickInst() {
        val n = maxN()
        AlertDialog.Builder(this).setTitle("Instances (max " + n + ")")
            .setItems((2..n).map { it.toString() }.toTypedArray()) { _, i -> instSel = i + 2; toast("N=" + instSel) }.show()
    }

    private fun pickPreset() {
        AlertDialog.Builder(this).setTitle("Preset")
            .setItems(arrayOf("SAFE — 4 NORMAL", "MID — 6 TURBO", "MAX — 10 BURST", "RUSH — " + maxN() + " RUSH")) { _, i ->
                when (i) {
                    0 -> { instSel = 4; modeSel = 0; parSel = 1 }
                    1 -> { instSel = 6; modeSel = 1; parSel = 2 }
                    2 -> { instSel = 10.coerceAtMost(maxN()); modeSel = 2; parSel = 2 }
                    else -> { instSel = maxN(); modeSel = 3; parSel = 2 }
                }
                toast("preset lag gaya")
                renderSettingsVals()
            }.show()
    }

    private fun pickSupport() {
        val box = LinearLayout(this).apply { setPadding(dp(20), dp(8), dp(20), 0) }
        supportField = EditText(this).apply {
            hint = "https://..."
            setText(prefs().getString("support", "") ?: "")
            setTextColor(TXT); setHintTextColor(TXT2)
        }
        box.addView(supportField)
        AlertDialog.Builder(this).setTitle("Support link").setView(box)
            .setPositiveButton("Save") { _, _ ->
                prefs().edit().putString("support", supportField.text.toString().trim()).apply()
                toast("save ho gaya")
            }.setNegativeButton("Cancel", null).show()
    }

    private fun buildAbout(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val c = card(18)
        c.addView(ImageView(this).apply {
            setImageResource(R.drawable.ic_hood)
            layoutParams = LinearLayout.LayoutParams(dp(56), dp(56))
        })
        c.addText("SwarmGrid", 22f, TXT, true).apply { setPadding(0, dp(12), 0, 0) }
        val ver = try {
            packageManager.getPackageInfo(packageName, 0).versionName ?: "?"
        } catch (e: Exception) { "?" }
        c.addText("v" + ver + " · build " + Build.VERSION.SDK_INT, 11f, TXT2)
        c.addText("Rooted Android traffic engine. Chromium instances, per-instance IPv6, human behaviour. Sab kuch phone pe — koi server nahi.",
            12f, TXT2).apply { setPadding(0, dp(12), 0, 0); maxLines = 6 }
        p.addView(c)

        val l = card(4)
        l.addText("Repository", "github.com/alionera/Auto-pilot", null) {
            open("https://github.com/alionera/Auto-pilot")
        }
        l.addView(divider())
        l.addText("Monetag", "direct + smartlink", null) { open("https://monetag.com/") }
        l.addView(divider())
        l.addText("Adsterra", "direct link", null) { open("https://adsterra.com/") }
        l.addView(divider())
        l.addText("PropellerAds", "direct + popunder", null) { open("https://propellerads.com/") }
        p.addView(l)
        p.addText("Android 8.0+ · Magisk · mobile data (IPv6 /64). WiFi pe IPv4 fallback.", 10f, TXT2)
            .apply { setPadding(dp(4), dp(6), dp(4), dp(16)) }
        return p
    }

    private fun buildNav(): LinearLayout {
        navBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            background = bg(SURF, 22, BORD, 1)
            setPadding(dp(6), dp(8), dp(6), dp(8))
        }
        val items = arrayOf(
            Triple(R.drawable.ic_home, "Home", 0),
            Triple(R.drawable.ic_link, "Links", 1),
            Triple(R.drawable.ic_activity, "Activity", 2),
            Triple(R.drawable.ic_settings, "Settings", 3)
        )
        for ((res, name, idx) in items) {
            val col = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
                isClickable = true
                contentDescription = name
                setOnClickListener { go(idx) }
            }
            val ic = icon(res, if (idx == 0) ACCENT else TXT2, 21).apply {
                layoutParams = LinearLayout.LayoutParams(dp(21), dp(21))
            }
            col.addView(ic)
            col.addText(name, 9f, if (idx == 0) ACCENT else TXT2, idx == 0).apply {
                gravity = Gravity.CENTER; setPadding(0, dp(4), 0, 0)
            }
            navBar.addView(col)
        }
        return navBar
    }

    private fun go(idx: Int) {
        if (idx == page) return
        page = idx
        pages.animate().alpha(0f).translationY(dp(6).toFloat()).setDuration(90).withEndAction {
            home.visibility = if (idx == 0) View.VISIBLE else View.GONE
            linksPage.visibility = if (idx == 1) View.VISIBLE else View.GONE
            actPage.visibility = if (idx == 2) View.VISIBLE else View.GONE
            setPage.visibility = if (idx == 3) View.VISIBLE else View.GONE
            aboutPage.visibility = if (idx == 4) View.VISIBLE else View.GONE
            pages.animate().alpha(1f).translationY(0f).setDuration(130).start()
            if (idx == 1) renderLinks()
            if (idx == 2) refreshActivity()
        }.start()
        for (i in 0 until navBar.childCount) {
            val c = navBar.getChildAt(i) as LinearLayout
            val on = i == idx
            (c.getChildAt(0) as ImageView).setColorFilter(if (on) ACCENT else TXT2)
            (c.getChildAt(1) as TextView).setTextColor(if (on) ACCENT else TXT2)
            if (on) c.animate().translationY(dp(-2).toFloat()).setDuration(120).start()
            else c.animate().translationY(0f).setDuration(120).start()
        }
    }

    private fun startEngine() {
        if (!Shell.hasRoot()) { toast("pehle root grant karo"); return }
        if (linkLines().isEmpty()) { toast("pehle link add karo"); go(1); return }
        val i = Intent(this, Engine::class.java).putExtra("action", "start")
            .putExtra("n", instSel).putExtra("mode", modeSel).putExtra("par", parSel)
            .putExtra("proxy", prefs().getString("proxy", "") ?: "")
        startForegroundService(i)
        File(dir(), "paused").delete()
        toast("engine start")
    }

    private fun stopEngine() {
        stopService(Intent(this, Engine::class.java))
        toast("engine stop")
    }

    private fun togglePause() {
        if (File(dir(), "paused").exists()) {
            startForegroundService(Intent(this, Engine::class.java).putExtra("action", "resume"))
            File(dir(), "paused").delete()
            toast("resume")
        } else {
            startForegroundService(Intent(this, Engine::class.java).putExtra("action", "pause"))
            File(dir(), "paused").writeText("1")
            toast("pause")
        }
    }

    private fun resetEngine() {
        startForegroundService(Intent(this, Engine::class.java).putExtra("action", "reset"))
        File(dir(), "paused").delete()
        toast("reset bheja")
    }

    private fun loop() {
        tick++
        if (tick % 2 == 0) refreshLive()
        if (tick % 5 == 0) { refreshStatus(); refreshTraffic() }
        if (page == 2) refreshActivity()
    }

    private fun tail(f: File, n: Int): List<String> =
        try { if (f.exists()) f.readLines().takeLast(n) else emptyList() } catch (e: Exception) { emptyList() }

    private fun cpuPercent(): Int {
        try {
            val l = File("/proc/stat").readLines().firstOrNull { it.startsWith("cpu ") } ?: return 0
            val p = l.trim().split(Regex("\\s+"))
            var total = 0L
            for (i in 1 until p.size) total += (p[i].toLongOrNull() ?: 0L)
            val idle = (p.getOrNull(4)?.toLongOrNull() ?: 0L)
            val dT = total - cpuPrevT
            val dI = idle - cpuPrevI
            cpuPrevT = total; cpuPrevI = idle
            if (dT <= 0) return 0
            return (((dT - dI) * 100) / dT).toInt().coerceIn(0, 100)
        } catch (e: Exception) { return 0 }
    }

    private fun netKb(): Long {
        try {
            var sum = 0L
            for (l in File("/proc/net/dev").readLines()) {
                val i = l.indexOf(':')
                if (i < 0) continue
                val p = l.substring(i + 1).trim().split(Regex("\\s+"))
                sum += (p.getOrNull(0)?.toLongOrNull() ?: 0L) + (p.getOrNull(8)?.toLongOrNull() ?: 0L)
            }
            val d = sum - netPrev
            netPrev = sum
            return if (d < 0) 0 else d / 1024
        } catch (e: Exception) { return 0 }
    }

    private fun refreshLive() {
        if (!::engineState.isInitialized) return
        val running = Shell.workers()
        val paused = File(dir(), "paused").exists()
        val temp = Shell.temp()

        when {
            paused -> {
                engineState.text = "PAUSED"
                engineState.setTextColor(WARNC)
                engineSub.text = "workers band · resume dabao"
            }
            running > 0 -> {
                engineState.text = "RUNNING"
                engineState.setTextColor(ACCENT)
                engineSub.text = running.toString() + " worker · " + temp + "°C · mode " +
                    arrayOf("NORMAL", "TURBO", "BURST", "RUSH")[modeSel]
            }
            else -> {
                engineState.text = "STOPPED"
                engineState.setTextColor(TXT2)
                engineSub.text = "engine band hai"
            }
        }
        pauseBtn.alpha = if (running > 0 || paused) 1f else 0.45f
        stopBtn.alpha = if (running > 0 || paused) 1f else 0.45f
        (pauseBtn.getChildAt(1) as TextView).text = if (paused) "  RESUME" else "  PAUSE"

        val cpu = cpuPercent()
        val net = netKb()
        val memTotal = Shell.memMb().toFloat().coerceAtLeast(1f)
        val avail = try {
            File("/proc/meminfo").readLines().firstOrNull { it.startsWith("MemAvailable") }
                ?.replace(Regex("[^0-9]"), "")?.toLong()?.div(1024) ?: 0L
        } catch (e: Exception) { 0L }
        val usedPct = ((memTotal - avail) / memTotal * 100).toInt().coerceIn(0, 100)
        cpuVal.text = cpu.toString() + "%"
        cpuVal.setTextColor(if (cpu > 80) ERRC else if (cpu > 50) WARNC else TXT)
        ramVal.text = usedPct.toString() + "%"
        ramVal.setTextColor(if (usedPct > 88) ERRC else if (usedPct > 70) WARNC else TXT)
        netVal.text = if (net > 1024) (net / 1024).toString() + "M" else net.toString() + "K"
        cpuSpark.push(cpu / 100f)

        val runLines = tail(File(dir(), "run.log"), 6)
        val newest = dir().listFiles()?.filter { it.name.startsWith("worker_") }?.maxByOrNull { it.lastModified() }
        val wLines = if (newest != null) tail(newest, 4).map { "[w" + newest.name.replace(Regex("[^0-9]"), "") + "] " + it.take(70) } else emptyList()
        val all = (runLines + wLines).filter { it.isNotBlank() }.takeLast(5)
        recentBox.removeAllViews()
        if (all.isEmpty()) recentBox.addText("koi activity nahi", 11f, TXT2)
        else for (l in all) recentBox.addText(l, 10f, TXT2).apply {
            typeface = Typeface.MONOSPACE; maxLines = 2; setPadding(0, dp(2), 0, dp(2))
        }
    }

    private fun refreshTraffic() {
        if (!::trCount.isInitialized) return
        val dayStart = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        var today = 0; var ok = 0; var bad = 0; var first = 0L; var views = 0L
        for (l in tail(File(dir(), "log.jsonl"), 3000)) {
            val ts = Regex("\"t\":(\\d+)").find(l)?.groupValues?.get(1)?.toLongOrNull() ?: continue
            if (ts < dayStart) continue
            if (first == 0L) first = ts
            today++
            if (l.contains("\"invalid\":false")) ok++
            if (l.contains("\"invalid\":true")) bad++
            Regex("\"viewable\":(\\d+)").find(l)?.let { views += it.groupValues[1].toLong() }
        }
        trCount.text = today.toString()
        trSub.text = "sessions · ok " + ok + " · invalid " + bad + " · view " + (views / 1000) + "s"
        val hrs = if (first > 0) ((System.currentTimeMillis() - first) / 3600000.0).coerceAtLeast(0.2) else 0.0
        if (hrs > 0) trSub.text = trSub.text.toString() + " · " + (today / hrs).toInt() + "/hr"
    }

    private fun refreshStatus() {
        if (!::headerStatus.isInitialized) return
        val root = Shell.run("id -u").trim() == "0"
        val env = Shell.run("command -v node >/dev/null && echo n; command -v chromium >/dev/null && echo c")
        val node = env.contains("n"); val chrome = env.contains("c")
        val ready = root && node && chrome
        headerStatus.text = if (ready) "READY" else "SETUP"
        headerStatus.setTextColor(if (ready) OKC else WARNC)
        headerStatus.background = bg(CARD, 20, if (ready) 0x5535D07F else 0x55FFB547, 1)
        diagCard.visibility = if (ready) View.GONE else View.VISIBLE
        diagText.text = when {
            !root -> "Root nahi mila. Magisk → Superuser → SwarmGrid ON."
            !node || !chrome -> "Termux packages missing. Settings → Advanced → Copy Termux setup."
            else -> ""
        }
        val sc = statusCard.getChildAt(1) as TextView
        sc.text = "root " + (if (root) "✓" else "✗") + " · node " + (if (node) "✓" else "✗") +
            " · chromium " + (if (chrome) "✓" else "✗") + " · Android " + Build.VERSION.RELEASE
        sc.setTextColor(if (ready) OKC else WARNC)
    }

    private fun refreshActivity() {
        if (!::actStats.isInitialized) return
        val f = File(dir(), "log.jsonl")
        if (!f.exists()) {
            actStats.text = "abhi koi session nahi"
            actList.removeAllViews()
            actList.addEmptyState("Log khali", "engine start karo — sessions yahan aayenge")
            return
        }
        val lines = tail(f, 300)
        var ok = 0; var bad = 0; var err = 0; var views = 0L; var ads = 0L
        for (l in lines) {
            if (l.contains("\"invalid\":false")) ok++
            if (l.contains("\"invalid\":true")) bad++
            if (l.contains("\"err\":")) err++
            Regex("\"viewable\":(\\d+)").find(l)?.let { views += it.groupValues[1].toLong() }
            Regex("\"ads\":(\\d+)").find(l)?.let { ads += it.groupValues[1].toLong() }
        }
        val done = ok + bad
        actStats.text = "sessions " + lines.size + " · ok " + ok + " · invalid " + bad + " · err " + err +
            "\nvalid-view " + (views / 1000) + "s · avg ads " + (if (done > 0) ads / done else 0)
        actList.removeAllViews()
        for (l in lines.takeLast(60).reversed()) actList.addView(logItem(l))
    }

    private fun logItem(raw: String): LinearLayout {
        val kind = when {
            raw.contains("\"err\":") -> ERRC
            raw.contains("\"invalid\":true") -> WARNC
            raw.contains("\"invalid\":false") -> OKC
            else -> TXT2
        }
        val tag = when {
            raw.contains("\"err\":") -> "ERR"
            raw.contains("\"invalid\":true") -> "WARN"
            raw.contains("\"invalid\":false") -> "OK"
            else -> "INFO"
        }
        val ts = Regex("\"t\":(\\d+)").find(raw)?.groupValues?.get(1)?.toLongOrNull()
        val hhmm = if (ts != null) {
            val c = Calendar.getInstance().apply { timeInMillis = ts }
            String.format("%02d:%02d:%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE), c.get(Calendar.SECOND))
        } else "--:--:--"
        return LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            background = bg(SURF, 10)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(6) }
            addText(tag, 9f, kind, true).apply {
                background = bg(CARD, 5, kind, 1); setPadding(dp(6), dp(2), dp(6), dp(2))
            }
            addText("  " + hhmm, 9f, TXT2).apply { typeface = Typeface.MONOSPACE }
            addText("  " + raw.take(120), 9f, TXT).apply { typeface = Typeface.MONOSPACE; maxLines = 2 }
        }
    }

    private fun copy(s: String) {
        (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager)
            .setPrimaryClip(ClipData.newPlainText("sg", s))
        toast("copy ho gaya")
    }

    private fun open(u: String) {
        try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u))) } catch (e: Exception) { toast("browser nahi mila") }
    }

    private fun toast(s: String) = Toast.makeText(this, s, Toast.LENGTH_SHORT).show()

    private class Spark(c: Context, private val col: Int) : View(c) {
        private val vals = ArrayList<Float>()
        private val p = Paint(Paint.ANTI_ALIAS_FLAG)
        fun push(v: Float) {
            vals.add(v.coerceIn(0f, 1f))
            while (vals.size > 40) vals.removeAt(0)
            invalidate()
        }
        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            if (vals.size < 2) return
            p.color = col
            p.style = Paint.Style.STROKE
            p.strokeWidth = 1.6f * resources.displayMetrics.density
            p.strokeCap = Paint.Cap.ROUND
            val w = width.toFloat()
            val h = height.toFloat()
            val step = w / 39f
            val path = Path()
            vals.forEachIndexed { i, v ->
                val x = i * step
                val y = h - 3f - v * (h - 8f)
                if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
            }
            canvas.drawPath(path, p)
        }
    }
}

// ============ EXTENSION FUNCTIONS FOR CLEANER UI CODE ============
private fun LinearLayout.addText(txt: String, size: Float, color: Int, bold: Boolean): TextView {
    val tv = text(txt, size, color, bold)
    addView(tv)
    return tv
}

private fun LinearLayout.addMiniBtn(label: String, res: Int, tint: Int = TXT2, onClick: () -> Unit): LinearLayout {
    val btn = miniBtn(label, res, tint, onClick)
    addView(btn)
    return btn
}

private fun LinearLayout.addStatCard(res: Int, caption: String, valRef: (TextView) -> Unit): LinearLayout {
    val c = statCard(res, caption, valRef)
    addView(c)
    return c
}

private fun LinearLayout.addEmptyState(msg: String, sub: String): LinearLayout {
    val c = emptyState(msg, sub)
    addView(c)
    return c
}
