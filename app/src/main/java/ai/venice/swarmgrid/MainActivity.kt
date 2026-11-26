package ai.venice.swarmgrid

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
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
import android.widget.*
import androidx.appcompat.app.AppCompatActivity
import java.io.File

class MainActivity : AppCompatActivity() {
    private lateinit var links: EditText
    private lateinit var nVal: SeekBar
    private lateinit var nLabel: TextView
    private lateinit var burst: Switch
    private lateinit var mode: Spinner
    private lateinit var log: TextView
    private lateinit var readyChip: TextView
    private lateinit var diag: LinearLayout
    private lateinit var pages: FrameLayout
    private lateinit var dash: LinearLayout
    private lateinit var actPage: LinearLayout
    private lateinit var setPage: LinearLayout
    private lateinit var actLog: TextView
    private lateinit var stats: TextView
    private lateinit var supportField: EditText
    private val ui = Handler(Looper.getMainLooper())
    private var page = 0

    private val BG = 0xFF060B0F.toInt()
    private val PANEL = 0xFF0C1A21.toInt()
    private val STROKE = 0x332FE9D6
    private val ACCENT = 0xFF2FE9D6.toInt()
    private val TEXT = 0xFFE6FBFA.toInt()
    private val MUTED = 0xFF7A9AA1.toInt()
    private val WARN = 0xFFFFB020.toInt()
    private val OK = 0xFF2BE08A.toInt()

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun box(fill: Int, radius: Int, stroke: Int = 0, sw: Int = 0) = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(radius).toFloat()
        setColor(fill)
        if (sw > 0) setStroke(dp(sw), stroke)
    }

    private fun txt(t: String, size: Float = 13f, color: Int = TEXT, bold: Boolean = false) = TextView(this).apply {
        text = t; textSize = size; setTextColor(color); gravity = Gravity.CENTER_VERTICAL
        if (bold) setTypeface(Typeface.DEFAULT_BOLD)
    }

    private fun card(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = box(PANEL, 18, STROKE, 1)
        setPadding(dp(16), dp(14), dp(16), dp(14))
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(12) }
    }

    private fun chip(t: String, color: Int) = txt(t, 11f, color, true).apply {
        background = box(0x22000000, 20, color, 1)
        setPadding(dp(12), dp(6), dp(12), dp(6)); gravity = Gravity.CENTER
    }

    private fun btn(t: String, primary: Boolean, color: Int = ACCENT): TextView = txt(t, 14f,
        if (primary) 0xFF04211E.toInt() else TEXT, true).apply {
        gravity = Gravity.CENTER
        background = if (primary)
            GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, intArrayOf(ACCENT, 0xFF1CC7B4.toInt()))
                .apply { cornerRadius = dp(26).toFloat() }
        else box(0xFF0E1A20.toInt(), 26, STROKE, 1)
        setPadding(dp(16), dp(14), dp(16), dp(14))
        isClickable = true; isFocusable = true
    }

    private fun tile(icon: String, value: String, caption: String, color: Int): LinearLayout {
        val t = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
            background = box(PANEL, 16, STROKE, 1)
            setPadding(dp(2), dp(12), dp(2), dp(12))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
        }
        t.addView(txt(icon, 18f, color).apply { gravity = Gravity.CENTER })
        t.addView(txt(value, 17f, TEXT, true).apply { gravity = Gravity.CENTER })
        t.addView(txt(caption, 10f, MUTED).apply { gravity = Gravity.CENTER })
        return t
    }

    private fun row(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) }
    }

    private fun send(action: String) {
        val i = Intent(this, Engine::class.java).putExtra("action", action)
        if (action == "start") {
            i.putExtra("n", nVal.progress + 4)
            i.putExtra("mode", mode.selectedItemPosition)
            i.putExtra("par", if (burst.isChecked) 2 else 1)
        }
        startForegroundService(i)
    }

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
            setPadding(dp(14), dp(10), dp(14), dp(6))
        }

        root.addView(header())
        pages = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(-1, 0, 1f)
        }
        dash = buildDashboard()
        actPage = buildActivity()
        setPage = buildSettings()
        pages.addView(dash, FrameLayout.LayoutParams(-1, -2))
        pages.addView(actPage, FrameLayout.LayoutParams(-1, -2))
        pages.addView(setPage, FrameLayout.LayoutParams(-1, -2))
        actPage.visibility = View.GONE
        setPage.visibility = View.GONE
        root.addView(ScrollView(this).apply { isFillViewport = true; addView(pages) })
        root.addView(nav())
        setContentView(root)

        refreshReady()
        ui.postDelayed(object : Runnable {
            override fun run() { if (page == 1) refreshActivity(); ui.postDelayed(this, 4000) }
        }, 4000)
    }

    private fun header(): LinearLayout {
        val h = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(4), dp(6), dp(4), dp(12))
        }
        h.addView(TextView(this).apply {
            text = "\u25C8"; textSize = 30f; setTextColor(ACCENT)
            setShadowLayer(14f, 0f, 0f, ACCENT)
        })
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginStart = dp(10) }
        }
        col.addView(txt("SwarmGrid", 22f, TEXT, true))
        col.addView(txt("POWER \u00B7 CONTROL \u00B7 TRAFFIC", 9f, MUTED))
        h.addView(col)
        readyChip = chip("\u25CF CHECK", MUTED)
        h.addView(readyChip)
        return h
    }

    private fun buildDashboard(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        val target = card()
        val th = row().apply { gravity = Gravity.CENTER_VERTICAL }
        th.addView(txt("\u25CE  TARGET CONNECTION", 12f, ACCENT, true).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        })
        th.addView(btn("Paste", false).apply {
            textSize = 12f; setPadding(dp(12), dp(7), dp(12), dp(7))
            setOnClickListener {
                val cm = getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager
                val c = cm.primaryClip?.getItemAt(0)?.text?.toString()
                if (c.isNullOrBlank()) toast("clipboard khali hai")
                else { links.setText(c); toast("paste ho gaya") }
            }
        })
        target.addView(th)
        links = EditText(this).apply {
            minLines = 3; textSize = 13f; setTextColor(TEXT); setHintTextColor(MUTED)
            hint = "https://tumhari-site.com/page\nL|https://shortener-link\nS|https://smartlink"
            setBackground(box(0xFF07141A.toInt(), 12, STROKE, 1))
            setPadding(dp(12), dp(10), dp(12), dp(10))
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) }
            val f = File(Shell.dir(this@MainActivity), "links.txt")
            if (f.exists()) setText(f.readText())
        }
        target.addView(links)
        target.addView(txt("https:// = site   \u00B7   L| = shortener   \u00B7   S| = smartlink   \u00B7   D| = direct",
            10f, MUTED).apply { setPadding(0, dp(8), 0, 0) })
        p.addView(target)

        val tiles = row()
        tiles.addView(tile("\u25B8", (nVal2() + 4).toString(), "Instances", ACCENT))
        tiles.addView(tile("\u2263", "2", "Parallel", ACCENT))
        tiles.addView(tile("\u26A1", "BURST", "Mode", ACCENT))
        tiles.addView(tile("\u25C8", if (Shell.hasRoot()) "ROOT" else "NO", "Root", if (Shell.hasRoot()) OK else WARN))
        p.addView(tiles)

        val cfg = card()
        cfg.addView(txt("\u2699  CONFIGURATION", 12f, ACCENT, true))
        val nr = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(10), 0, 0)
        }
        nLabel = txt("Instances: 6", 13f, TEXT)
        nr.addView(nLabel, LinearLayout.LayoutParams(0, -2, 1f))
        nr.addView(btn("+", false).apply {
            textSize = 16f; setPadding(dp(14), dp(4), dp(14), dp(4))
            setOnClickListener { if (nVal.progress < nVal.max) nVal.progress += 1 }
        })
        cfg.addView(nr)
        nVal = SeekBar(this).apply {
            max = 6; progress = 2
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, v: Int, f: Boolean) {
                    nLabel.text = "Instances: ${v + 4}"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        cfg.addView(nVal)

        val mr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(4), 0, 0) }
        mr.addView(txt("Mode:", 13f, TEXT), LinearLayout.LayoutParams(0, -2, 1f))
        mode = Spinner(this).apply {
            adapter = ArrayAdapter(this@MainActivity, android.R.layout.simple_spinner_dropdown_item,
                arrayOf("NORMAL \u2014 700/hr", "TURBO \u2014 1200/hr", "BURST \u2014 2000/hr"))
            setSelection(2)
            background = box(0xFF07141A.toInt(), 10, STROKE, 1)
            layoutParams = LinearLayout.LayoutParams(dp(190), -2)
        }
        mr.addView(mode)
        cfg.addView(mr)

        val pr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(10), 0, 0) }
        pr.addView(txt("Parallel Tabs (PAR=2)", 13f, TEXT), LinearLayout.LayoutParams(0, -2, 1f))
        burst = Switch(this).apply { isChecked = true }
        pr.addView(burst)
        cfg.addView(pr)
        p.addView(cfg)

        p.addView(btn("\u25B6  AUTOPILOT START", true).apply {
            textSize = 16f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) }
            setOnClickListener {
                if (!Shell.hasRoot()) { toast("pehle root grant karo"); return@setOnClickListener }
                if (links.text.toString().isBlank()) { toast("links daalo"); return@setOnClickListener }
                File(Shell.dir(this@MainActivity), "links.txt").writeText(links.text.toString().trim())
                send("start")
                append("[INFO] autopilot start")
            }
        })
        val ctl = row()
        ctl.addView(btn("\u25A0  STOP", false).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { stopService(Intent(this@MainActivity, Engine::class.java)); append("[INFO] stop") }
        })
        ctl.addView(btn("\u2016  PAUSE", false).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { send("pause"); append("[INFO] pause") }
        })
        ctl.addView(btn("\u21BB  RESET", false).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
            setOnClickListener { send("reset"); append("[INFO] reset") }
        })
        p.addView(ctl)

        val lg = card()
        val lh = row().apply { gravity = Gravity.CENTER_VERTICAL }
        lh.addView(txt("\u203A_  SYSTEM LOGS", 12f, ACCENT, true).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        })
        lh.addView(btn("Copy", false).apply {
            textSize = 11f; setPadding(dp(12), dp(6), dp(12), dp(6))
            setOnClickListener {
                val cm = getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager
                cm.setPrimaryClip(android.content.ClipData.newPlainText("log", log.text))
                toast("copy ho gaya")
            }
        })
        lg.addView(lh)
        log = txt("", 10f, 0xFFB9E8E2.toInt()).apply {
            typeface = Typeface.MONOSPACE
            background = box(0xFF050F14.toInt(), 10)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, dp(150)).apply { topMargin = dp(8) }
            setTextIsSelectable(true)
        }
        lg.addView(log)
        p.addView(lg)

        diag = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
            background = box(0x1AFFB020, 16, WARN, 1)
            setPadding(dp(14), dp(12), dp(14), dp(12))
        }
        diag.addView(txt("\u26A0", 16f, WARN).apply { setPadding(0, 0, dp(10), 0) })
        diag.addView(txt("Root access chahiye. Magisk me is app ko grant karo.",
            11f, 0xFFF6DDAF.toInt()).apply { layoutParams = LinearLayout.LayoutParams(0, -2, 1f) })
        diag.addView(btn("Fix", false, WARN).apply {
            textSize = 11f; setPadding(dp(12), dp(6), dp(12), dp(6))
            setOnClickListener {
                append("[CHECK] " + Shell.run("id").trim().take(60))
                refreshReady()
                if (!Shell.hasRoot()) toast("Magisk app kholo > Superuser > SwarmGrid ON")
            }
        })
        p.addView(diag)

        append("[INFO] SwarmGrid v3.2 ready")
        append("[INFO] " + Shell.run("id").trim().take(80))
        return p
    }

    private fun nVal2() = 2

    private fun buildActivity(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val c = card()
        c.addView(txt("ACTIVITY", 12f, ACCENT, true))
        stats = txt("—", 12f, TEXT).apply { setPadding(0, dp(8), 0, dp(8)) }
        c.addView(stats)
        c.addView(btn("Refresh", false).apply {
            setOnClickListener { refreshActivity() }
        })
        p.addView(c)
        actLog = txt("", 10f, 0xFFB9E8E2.toInt()).apply {
            typeface = Typeface.MONOSPACE
            background = box(0xFF050F14.toInt(), 12, STROKE, 1)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            setTextIsSelectable(true)
        }
        p.addView(actLog)
        return p
    }

    private fun buildSettings(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        val sp = card()
        sp.addView(txt("\u2665  SUPPORT / PAISE WALI SITES", 12f, ACCENT, true))
        sp.addView(txt("Yahan se apna direct link aur smartlink banao, phir Dashboard me paste karo.",
            11f, MUTED).apply { setPadding(0, dp(6), 0, dp(10)) })
        for ((n, u) in listOf(
            "Monetag \u2014 direct + smartlink" to "https://monetag.com",
            "Adsterra \u2014 direct link" to "https://adsterra.com",
            "PropellerAds \u2014 direct + popunder" to "https://propellerads.com"
        )) {
            sp.addView(btn(n, false).apply {
                textSize = 12f
                layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(8) }
                setOnClickListener { open(u) }
            })
        }
        sp.addView(txt("Apna support / donation link", 11f, MUTED).apply { setPadding(0, dp(8), 0, dp(6)) })
        supportField = EditText(this).apply {
            textSize = 12f; setTextColor(TEXT); setHintTextColor(MUTED)
            hint = "https://..."
            setBackground(box(0xFF07141A.toInt(), 10, STROKE, 1))
            setPadding(dp(12), dp(8), dp(12), dp(8))
            setText(getSharedPreferences("sg", 0).getString("support", "") ?: "")
        }
        sp.addView(supportField)
        sp.addView(btn("Save link", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) }
            setOnClickListener {
                getSharedPreferences("sg", 0).edit().putString("support", supportField.text.toString().trim()).apply()
                toast("save ho gaya")
            }
        })
        sp.addView(btn("Open my support link", true).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) }
            setOnClickListener {
                val u = getSharedPreferences("sg", 0).getString("support", "") ?: ""
                if (u.isBlank()) toast("pehle link save karo") else open(u)
            }
        })
        p.addView(sp)

        val sys = card()
        sys.addView(txt("\u2699  SYSTEM", 12f, ACCENT, true))
        sys.addView(btn("Battery exempt", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10); bottomMargin = dp(8) }
            setOnClickListener {
                startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName")))
            }
        })
        sys.addView(btn("ROOT + ENV CHECK", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(8) }
            setOnClickListener {
                page = 1; show(1)
                actLog.text = Shell.run("bash ${Shell.dir(this@MainActivity).path}/check_env.sh")
                refreshReady()
            }
        })
        sys.addView(btn("Open Termux setup", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2)
            setOnClickListener { toast("pkg install -y nodejs iproute2 gawk x11-repo curl && pkg install -y chromium") }
        })
        sys.addView(txt("v3.2 \u00B7 mobile data chahiye (IPv6 /64)", 10f, MUTED).apply {
            setPadding(0, dp(10), 0, 0)
        })
        p.addView(sys)
        return p
    }

    private fun nav(): LinearLayout {
        val n = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            background = box(PANEL, 20, STROKE, 1)
            setPadding(0, dp(8), 0, dp(8))
        }
        for ((idx, pair) in listOf("\u2302" to "Dashboard", "\u2261" to "Activity", "\u2699" to "Settings").withIndex()) {
            val col = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
                isClickable = true
                setOnClickListener { page = idx; show(idx) }
            }
            col.addView(txt(pair.first, 17f, if (idx == 0) ACCENT else MUTED).apply { gravity = Gravity.CENTER })
            col.addView(txt(pair.second, 10f, if (idx == 0) ACCENT else MUTED).apply { gravity = Gravity.CENTER })
            n.addView(col)
        }
        return n
    }

    private fun show(idx: Int) {
        dash.visibility = if (idx == 0) View.VISIBLE else View.GONE
        actPage.visibility = if (idx == 1) View.VISIBLE else View.GONE
        setPage.visibility = if (idx == 2) View.VISIBLE else View.GONE
        if (idx == 1) refreshActivity()
    }

    private fun refreshActivity() {
        val f = File(Shell.dir(this), "log.jsonl")
        if (!f.exists()) { stats.text = "abhi koi session nahi"; actLog.text = ""; return }
        val lines = try { f.readLines().takeLast(400) } catch (e: Exception) { emptyList() }
        var ok = 0; var bad = 0; var views = 0L
        for (l in lines) {
            if (l.contains("\"invalid\":false")) ok++
            if (l.contains("\"invalid\":true")) bad++
            val m = Regex("\"viewable\":(\\d+)").find(l)
            if (m != null) views += m.groupValues[1].toLong()
        }
        val total = ok + bad
        stats.text = "sessions: $total   ok: $ok   invalid: $bad\nvalid-view ms: $views"
        actLog.text = lines.takeLast(60).joinToString("\n")
    }

    private fun append(s: String) {
        val cur = log.text.toString().lines().takeLast(40).toMutableList()
        cur.add(s)
        log.text = cur.joinToString("\n")
    }

    private fun refreshReady() {
        if (Shell.hasRoot()) {
            readyChip.text = "\u25CF READY"
            readyChip.setTextColor(OK)
            readyChip.background = box(0x22000000, 20, OK, 1)
            diag.visibility = View.GONE
        } else {
            readyChip.text = "\u25CF NO ROOT"
            readyChip.setTextColor(WARN)
            readyChip.background = box(0x22000000, 20, WARN, 1)
            diag.visibility = View.VISIBLE
        }
    }

    private fun open(u: String) {
        try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u))) } catch (e: Exception) { toast("browser nahi mila") }
    }

    private fun toast(s: String) = Toast.makeText(this, s, Toast.LENGTH_SHORT).show()
}
