#!/data/data/com.termux/files/usr/bin/bash
set -e
cd "$HOME/Auto-pilot"

cat > app/src/main/java/ai/venice/swarmgrid/Shell.kt <<'KOT'
package ai.venice.swarmgrid

import android.content.Context
import java.io.File
import java.util.concurrent.TimeUnit

object Shell {
    private val SUS = arrayOf("/system/bin/su", "/system/xbin/su", "/sbin/su",
        "/debug_ramdisk/su", "/data/adb/magisk/su", "su")
    private val ENVP = "export PATH=/data/data/com.termux/files/usr/bin:/system/bin:/system/xbin:\$PATH; "

    fun dir(c: Context): File = File(c.filesDir, "sg").apply { mkdirs() }

    fun install(c: Context) {
        val d = dir(c)
        try {
            for (n in c.assets.list("") ?: emptyArray()) {
                if (n == "images" || n == "webkit") continue
                try {
                    val f = File(d, n)
                    c.assets.open(n).use { i -> f.outputStream().use { o -> i.copyTo(o) } }
                    f.setExecutable(true, false)
                } catch (e: Exception) {}
            }
        } catch (e: Exception) {}
    }

    private fun su(): String? { for (s in SUS) if (File(s).exists()) return s; return null }

    fun run(cmd: String): String = try {
        val bin = su() ?: "/system/bin/sh"
        val p = ProcessBuilder(bin, "-c", ENVP + cmd).redirectErrorStream(true).start()
        val out = p.inputStream.bufferedReader().readText()
        p.waitFor(45, TimeUnit.SECONDS)
        out
    } catch (e: Exception) { e.message ?: "" }

    fun runAsync(cmd: String) { Thread { run(cmd) }.start() }
    fun hasRoot(): Boolean = run("id -u").trim().endsWith("0")
    fun memMb(): Int = try {
        File("/proc/meminfo").readLines().firstOrNull { it.startsWith("MemTotal") }
            ?.replace(Regex("[^0-9]"), "")?.toInt()?.div(1024) ?: 0
    } catch (e: Exception) { 0 }
}
KOT

cat > app/src/main/java/ai/venice/swarmgrid/MainActivity.kt <<'KOT'
package ai.venice.swarmgrid

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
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
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import java.io.File

class MainActivity : AppCompatActivity() {

    private val BG = 0xFF05090C.toInt()
    private val PANEL = 0xFF08141B.toInt()
    private val STROKE = 0x332FE9D6
    private val ACCENT = 0xFF2FE9D6.toInt()
    private val ACCENT2 = 0xFF12A899.toInt()
    private val TEXT = 0xFFE6FBFA.toInt()
    private val MUTED = 0xFF6E8B92.toInt()
    private val WARN = 0xFFFFB020.toInt()
    private val OK = 0xFF2BE08A.toInt()
    private val BAD = 0xFFFF5C5C.toInt()

    private lateinit var links: EditText
    private lateinit var nVal: SeekBar
    private lateinit var nLabel: TextView
    private lateinit var parSwitch: Switch
    private lateinit var mode: Spinner
    private lateinit var modeHint: TextView
    private lateinit var ramLine: TextView
    private lateinit var logView: TextView
    private lateinit var strip: TextView
    private lateinit var readyChip: TextView
    private lateinit var diag: LinearLayout
    private lateinit var diagText: TextView
    private lateinit var pages: FrameLayout
    private lateinit var dash: LinearLayout
    private lateinit var actPage: LinearLayout
    private lateinit var setPage: LinearLayout
    private lateinit var actLog: TextView
    private lateinit var stats: TextView
    private lateinit var supportField: EditText
    private lateinit var proxyField: EditText
    private lateinit var pauseBtn: TextView
    private lateinit var instTile: TextView
    private lateinit var parTile: TextView
    private lateinit var modeTile: TextView
    private lateinit var rootTile: TextView
    private val ui = Handler(Looper.getMainLooper())
    private var page = 0
    private var tick = 0

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun box(fill: Int, radius: Int, stroke: Int = 0, sw: Int = 0) = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(radius).toFloat()
        setColor(fill)
        if (sw > 0) setStroke(dp(sw), stroke)
    }

    private fun txt(t: String, size: Float = 13f, color: Int = TEXT, bold: Boolean = false) =
        TextView(this).apply {
            text = t; textSize = size; setTextColor(color); gravity = Gravity.CENTER_VERTICAL
            if (bold) setTypeface(Typeface.DEFAULT_BOLD)
        }

    private fun card(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = box(PANEL, 18, STROKE, 1)
        setPadding(dp(16), dp(14), dp(16), dp(14))
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(12) }
    }

    private fun row(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) }
    }

    private fun btn(t: String, primary: Boolean, color: Int = ACCENT): TextView =
        txt(t, 14f, if (primary) 0xFF04211E.toInt() else TEXT, true).apply {
            gravity = Gravity.CENTER
            background = if (primary)
                GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, intArrayOf(ACCENT, ACCENT2))
                    .apply { cornerRadius = dp(26).toFloat() }
            else box(0xFF0C1A21.toInt(), 26, STROKE, 1)
            setPadding(dp(16), dp(14), dp(16), dp(14))
            isClickable = true; isFocusable = true
        }

    private fun tile(icon: String, caption: String, color: Int): LinearLayout {
        val t = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
            background = box(PANEL, 16, STROKE, 1)
            setPadding(dp(2), dp(12), dp(2), dp(12))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
        }
        t.addView(txt(icon, 17f, color).apply { gravity = Gravity.CENTER })
        val v = txt("—", 17f, TEXT, true).apply { gravity = Gravity.CENTER }
        t.addView(v)
        t.addView(txt(caption, 10f, MUTED).apply { gravity = Gravity.CENTER })
        t.tag = v
        return t
    }

    private fun val_(t: LinearLayout): TextView = t.tag as TextView

    private fun send(action: String, start: Boolean = false) {
        val i = Intent(this, Engine::class.java).putExtra("action", action)
        if (start) {
            i.putExtra("n", nVal.progress + 4)
            i.putExtra("mode", mode.selectedItemPosition)
            i.putExtra("par", if (parSwitch.isChecked) 2 else 1)
            i.putExtra("proxy", getSharedPreferences("sg", 0).getString("proxy", "") ?: "")
        }
        startForegroundService(i)
    }

    private fun dir() = Shell.dir(this)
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
            setPadding(dp(14), dp(10), dp(14), dp(6))
        }
        root.addView(header())
        pages = FrameLayout(this).apply { layoutParams = LinearLayout.LayoutParams(-1, 0, 1f) }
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
            override fun run() { loop(); ui.postDelayed(this, 1500) }
        }, 600)
    }

    private fun header(): LinearLayout {
        val h = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(4), dp(6), dp(4), dp(12))
        }
        h.addView(ImageView(this).apply {
            setImageResource(R.drawable.ic_hood)
            layoutParams = LinearLayout.LayoutParams(dp(46), dp(46))
        })
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginStart = dp(10) }
        }
        col.addView(txt("SwarmGrid", 22f, TEXT, true))
        col.addView(txt("POWER · CONTROL · TRAFFIC", 9f, MUTED))
        h.addView(col)
        readyChip = txt("● CHECK", 11f, MUTED, true).apply {
            background = box(0x22000000, 20, MUTED, 1)
            setPadding(dp(12), dp(6), dp(12), dp(6)); gravity = Gravity.CENTER
        }
        h.addView(readyChip)
        return h
    }

    private fun buildDashboard(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        val target = card()
        val th = row().apply { gravity = Gravity.CENTER_VERTICAL }
        th.addView(txt("◎  TARGET CONNECTION", 12f, ACCENT, true).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        })
        th.addView(btn("Paste", false).apply {
            textSize = 12f; setPadding(dp(12), dp(7), dp(12), dp(7))
            setOnClickListener {
                val cm = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
                val c = cm.primaryClip?.getItemAt(0)?.text?.toString()
                if (c.isNullOrBlank()) toast("clipboard khali hai") else { links.setText(c); toast("paste ho gaya") }
            }
        })
        target.addView(th)
        links = EditText(this).apply {
            minLines = 3; textSize = 13f; setTextColor(TEXT); setHintTextColor(MUTED)
            hint = "https://tumhari-site.com/page\nL|https://shortener-link\nS|https://smartlink"
            setBackground(box(0xFF061016.toInt(), 12, STROKE, 1))
            setPadding(dp(12), dp(10), dp(12), dp(10))
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) }
            val f = File(dir(), "links.txt")
            if (f.exists()) setText(f.readText().trim())
        }
        target.addView(links)
        target.addView(txt("https:// = site · L| = shortener · S| = smartlink · D| = direct",
            10f, MUTED).apply { setPadding(0, dp(8), 0, 0) })
        p.addView(target)

        val tiles = row()
        val t1 = tile("▸", "Running", ACCENT); val t2 = tile("≣", "Parallel", ACCENT)
        val t3 = tile("⚡", "Mode", ACCENT); val t4 = tile("◈", "Root", WARN)
        tiles.addView(t1); tiles.addView(t2); tiles.addView(t3); tiles.addView(t4)
        p.addView(tiles)
        instTile = val_(t1); parTile = val_(t2); modeTile = val_(t3); rootTile = val_(t4)
        parTile.text = "1"

        val cfg = card()
        cfg.addView(txt("⚙  CONFIGURATION", 12f, ACCENT, true))
        ramLine = txt("RAM — · recommend N —", 10f, MUTED).apply { setPadding(0, dp(6), 0, 0) }
        cfg.addView(ramLine)

        val presets = row().apply { setPadding(0, dp(10), 0, 0) }
        presets.addView(btn("SAFE", false).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { preset(4, 0, false) }
        })
        presets.addView(btn("BALANCED", false).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { preset(6, 1, true) }
        })
        presets.addView(btn("MAX", false).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { preset(maxN().coerceAtMost(10), 2, true) }
        })
        presets.addView(btn("RUSH", true).apply {
            textSize = 11f; setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
            setOnClickListener { preset(maxN(), 3, true) }
        })
        cfg.addView(presets)

        val nr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(10), 0, 0) }
        nLabel = txt("Instances: 6", 13f, TEXT)
        nr.addView(nLabel, LinearLayout.LayoutParams(0, -2, 1f))
        nr.addView(btn("−", false).apply {
            textSize = 16f; setPadding(dp(14), dp(4), dp(14), dp(4))
            setOnClickListener { if (nVal.progress > 0) nVal.progress -= 1 }
        })
        nr.addView(btn("+", false).apply {
            textSize = 16f; setPadding(dp(14), dp(4), dp(14), dp(4))
            setOnClickListener { if (nVal.progress < nVal.max) nVal.progress += 1 }
        })
        cfg.addView(nr)
        nVal = SeekBar(this).apply {
            max = 12; progress = 2
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, v: Int, f: Boolean) { nLabel.text = "Instances: ${v + 4}" }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        cfg.addView(nVal)

        val mr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(4), 0, 0) }
        mr.addView(txt("Mode:", 13f, TEXT), LinearLayout.LayoutParams(0, -2, 1f))
        mode = Spinner(this).apply {
            adapter = ArrayAdapter(this@MainActivity, android.R.layout.simple_spinner_dropdown_item,
                arrayOf("NORMAL", "TURBO", "BURST", "RUSH"))
            setSelection(2)
            background = box(0xFF061016.toInt(), 10, STROKE, 1)
            layoutParams = LinearLayout.LayoutParams(dp(150), -2)
        }
        mr.addView(mode)
        cfg.addView(mr)
        modeHint = txt("", 10f, MUTED).apply { setPadding(0, dp(6), 0, 0) }
        cfg.addView(modeHint)
        mode.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(a: AdapterView<*>?, v: View?, pos: Int, id: Long) {
                modeHint.text = when (pos) {
                    0 -> "25-60s · 42°C · ~700/hr"
                    1 -> "12-25s · 46°C · ~1200/hr"
                    2 -> "8-14s · 48°C · ~2000/hr"
                    else -> "5-9s · 50°C · ~2500-3000/hr · fan chahiye"
                }
                modeTile.text = arrayOf("NORMAL", "TURBO", "BURST", "RUSH")[pos]
            }
            override fun onNothingSelected(a: AdapterView<*>?) {}
        }

        val pr = row().apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(10), 0, 0) }
        pr.addView(txt("Parallel Tabs (PAR=2)", 13f, TEXT), LinearLayout.LayoutParams(0, -2, 1f))
        parSwitch = Switch(this).apply { isChecked = true }
        parSwitch.setOnCheckedChangeListener { _, on -> parTile.text = if (on) "2" else "1" }
        pr.addView(parSwitch)
        cfg.addView(pr)
        p.addView(cfg)

        p.addView(btn("▶  AUTOPILOT START", true).apply {
            textSize = 16f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) }
            setOnClickListener {
                if (!Shell.hasRoot()) { toast("pehle root grant karo"); return@setOnClickListener }
                if (links.text.toString().isBlank()) { toast("links daalo"); return@setOnClickListener }
                File(dir(), "links.txt").writeText(links.text.toString().trim())
                File(dir(), "paused").delete()
                send("start", true)
            }
        })

        val ctl = row()
        ctl.addView(btn("■  STOP", false).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
            setOnClickListener { stopService(Intent(this@MainActivity, Engine::class.java)) }
        })
        pauseBtn = btn("‖  PAUSE", false)
        pauseBtn.layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(8) }
        pauseBtn.setOnClickListener {
            if (File(dir(), "paused").exists()) { send("resume"); File(dir(), "paused").delete() }
            else { send("pause"); File(dir(), "paused").writeText("1") }
        }
        ctl.addView(pauseBtn)
        ctl.addView(btn("↻  RESET", false).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
            setOnClickListener {
                AlertDialog.Builder(this@MainActivity).setTitle("RESET")
                    .setMessage("Workers, chromium, netns, logs, cookies saaf honge. Links rahenge.")
                    .setPositiveButton("Kar do") { _, _ ->
                        send("reset"); File(dir(), "paused").delete(); logView.text = "reset bheja gaya"
                    }
                    .setNegativeButton("Ruko", null).show()
            }
        })
        p.addView(ctl)

        strip = txt("—", 11f, MUTED).apply {
            background = box(0xFF061016.toInt(), 10, STROKE, 1)
            setPadding(dp(12), dp(8), dp(12), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) }
        }
        p.addView(strip)

        val lg = card()
        val lh = row().apply { gravity = Gravity.CENTER_VERTICAL }
        lh.addView(txt("›_  SYSTEM LOGS", 12f, ACCENT, true).apply {
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        })
        lh.addView(btn("Copy", false).apply {
            textSize = 11f; setPadding(dp(12), dp(6), dp(12), dp(6))
            setOnClickListener {
                (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager)
                    .setPrimaryClip(ClipData.newPlainText("log", logView.text))
                toast("copy ho gaya")
            }
        })
        lg.addView(lh)
        logView = txt("engine band hai — START dabao", 10f, 0xFFB9E8E2.toInt()).apply {
            typeface = Typeface.MONOSPACE
            background = box(0xFF040C11.toInt(), 10)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) }
            setTextIsSelectable(true)
        }
        lg.addView(logView)
        p.addView(lg)

        diag = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
            background = box(0x1AFFB020, 16, WARN, 1)
            setPadding(dp(14), dp(12), dp(14), dp(12))
        }
        diag.addView(txt("⚠", 16f, WARN).apply { setPadding(0, 0, dp(10), 0) })
        diagText = txt("Root chahiye. Magisk → Superuser → SwarmGrid ON.", 11f, 0xFFF6DDAF.toInt())
        diagText.layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        diag.addView(diagText)
        diag.addView(btn("Fix", false, WARN).apply {
            textSize = 11f; setPadding(dp(12), dp(6), dp(12), dp(6))
            setOnClickListener { refreshReady(); toast("Magisk → Superuser → SwarmGrid ON") }
        })
        p.addView(diag)
        return p
    }

    private fun preset(n: Int, m: Int, par: Boolean) {
        nVal.progress = (n - 4).coerceIn(0, nVal.max)
        mode.setSelection(m)
        parSwitch.isChecked = par
        toast("preset: N=${nVal.progress + 4} · PAR=${if (par) 2 else 1}")
    }

    private fun buildActivity(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val c = card()
        c.addView(txt("ACTIVITY", 12f, ACCENT, true))
        stats = txt("abhi koi session nahi", 12f, TEXT).apply { setPadding(0, dp(8), 0, dp(8)) }
        c.addView(stats)
        c.addView(btn("Refresh", false).apply { setOnClickListener { refreshActivity() } })
        p.addView(c)
        actLog = txt("", 10f, 0xFFB9E8E2.toInt()).apply {
            typeface = Typeface.MONOSPACE
            background = box(0xFF040C11.toInt(), 12, STROKE, 1)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            setTextIsSelectable(true)
        }
        p.addView(actLog)
        return p
    }

    private fun platformRow(c: LinearLayout, name: String, kind: String, url: String) {
        c.addView(btn(name + "  ·  " + kind, false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(8) }
            setOnClickListener { open(url) }
        })
    }

    private fun buildSettings(): LinearLayout {
        val p = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        val sp = card()
        sp.addView(txt("♥  PLATFORMS", 12f, ACCENT, true))
        sp.addView(txt("Shortener pe L| lagao. Direct/smart pe D| ya S|. Apni site pe bina prefix.",
            11f, MUTED).apply { setPadding(0, dp(6), 0, dp(10)) })
        for ((n, u) in listOf(
            "LinkShortX" to "https://linkshortx.in/", "ShrinkMe" to "https://shrinkme.io/",
            "Ouo.io" to "https://ouo.io/", "ShrtFly" to "https://shrtfly.com/",
            "ShrinkEarn" to "https://shrinkearn.com/", "fc.lc" to "https://fc.lc/",
            "GPLinks" to "https://gplinks.in/", "exe.io" to "https://exe.io/",
            "ClicksFly" to "https://clicksfly.com/", "Linkvertise" to "https://linkvertise.com/",
            "LootLabs" to "https://lootlabs.com/", "Cuty.io" to "https://cuty.io/",
            "Shortun" to "https://shortun.com/", "clk.sh" to "https://clk.sh/"
        )) platformRow(sp, n, "L|", u)
        for ((n, u) in listOf(
            "Monetag" to "https://monetag.com/", "Adsterra" to "https://adsterra.com/",
            "PropellerAds" to "https://propellerads.com/"
        )) platformRow(sp, n, "D| / S|", u)
        for ((n, u) in listOf(
            "AdSense" to "https://adsense.google.com/", "Ad Manager" to "https://admanager.google.com/",
            "Media.net" to "https://www.media.net/"
        )) platformRow(sp, n, "site", u)
        p.addView(sp)

        val px = card()
        px.addView(txt("☁  PROXY (optional)", 12f, ACCENT, true))
        px.addView(txt("socks5://user:pass@host:port — laga do to ASN bhi badalta hai.",
            11f, MUTED).apply { setPadding(0, dp(6), 0, dp(8)) })
        proxyField = EditText(this).apply {
            textSize = 12f; setTextColor(TEXT); setHintTextColor(MUTED)
            hint = "socks5://..."
            setBackground(box(0xFF061016.toInt(), 10, STROKE, 1))
            setPadding(dp(12), dp(8), dp(12), dp(8))
            setText(getSharedPreferences("sg", 0).getString("proxy", "") ?: "")
        }
        px.addView(proxyField)
        px.addView(btn("Save proxy", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) }
            setOnClickListener {
                getSharedPreferences("sg", 0).edit().putString("proxy", proxyField.text.toString().trim()).apply()
                toast("save ho gaya — START pe lagega")
            }
        })
        p.addView(px)

        val dn = card()
        dn.addView(txt("★  MY DONATION LINK", 12f, ACCENT, true))
        supportField = EditText(this).apply {
            textSize = 12f; setTextColor(TEXT); setHintTextColor(MUTED); hint = "https://..."
            setBackground(box(0xFF061016.toInt(), 10, STROKE, 1))
            setPadding(dp(12), dp(8), dp(12), dp(8))
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) }
            setText(getSharedPreferences("sg", 0).getString("support", "") ?: "")
        }
        dn.addView(supportField)
        dn.addView(btn("Save", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) }
            setOnClickListener {
                getSharedPreferences("sg", 0).edit().putString("support", supportField.text.toString().trim()).apply()
                toast("save ho gaya")
            }
        })
        p.addView(dn)

        val sys = card()
        sys.addView(txt("⚙  SYSTEM", 12f, ACCENT, true))
        sys.addView(btn("Battery exempt", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10); bottomMargin = dp(8) }
            setOnClickListener {
                startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:" + packageName)))
            }
        })
        sys.addView(btn("ROOT + ENV CHECK", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(8) }
            setOnClickListener {
                page = 1; show(1)
                actLog.text = Shell.run("bash " + dir().path + "/check_env.sh")
                refreshReady()
            }
        })
        sys.addView(btn("Copy Termux setup", false).apply {
            textSize = 12f
            layoutParams = LinearLayout.LayoutParams(-1, -2)
            setOnClickListener {
                (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(
                    ClipData.newPlainText("cmd",
                        "pkg update -y && pkg install -y nodejs iproute2 gawk x11-repo curl && pkg install -y chromium"))
                toast("Termux me paste karo")
            }
        })
        sys.addView(txt("v3.7 · mobile data + IPv6 · WiFi pe IPv4 fallback", 10f, MUTED)
            .apply { setPadding(0, dp(10), 0, 0) })
        p.addView(sys)
        return p
    }

    private fun nav(): LinearLayout {
        val n = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            background = box(PANEL, 20, STROKE, 1)
            setPadding(0, dp(8), 0, dp(8))
        }
        for ((idx, pair) in listOf("⌂" to "Dashboard", "≡" to "Activity", "⚙" to "Settings").withIndex()) {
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

    private fun loop() {
        tick++
        if (tick % 2 == 0) refreshLive()
        if (tick % 4 == 0) refreshReady()
        if (page == 1) refreshActivity()
    }

    private fun tail(f: File, n: Int): List<String> =
        try { if (f.exists()) f.readLines().takeLast(n) else emptyList() } catch (e: Exception) { emptyList() }

    private fun refreshLive() {
        if (!::logView.isInitialized) return
        val d = dir()
        val out = Shell.run("echo w=$(pgrep -f worker.js | wc -l); echo t=$(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)")
        var running = 0
        var temp = 0
        for (l in out.lines()) {
            if (l.startsWith("w=")) running = l.drop(2).trim().toIntOrNull() ?: 0
            if (l.startsWith("t=")) temp = (l.drop(2).trim().toIntOrNull() ?: 0) / 1000
        }
        val paused = File(d, "paused").exists()
        instTile.text = if (paused) "0" else running.toString()
        instTile.setTextColor(if (paused) WARN else if (running > 0) OK else MUTED)
        pauseBtn.text = if (paused) "▶  RESUME" else "‖  PAUSE"
        ramLine.text = "RAM " + Shell.memMb() + "MB · recommend N=" + maxN()
        strip.text = "running: " + running + " · temp: " + (if (temp > 0) temp.toString() + "°C" else "—") +
            " · " + (if (paused) "PAUSED" else "live")

        val runLines = tail(File(d, "run.log"), 12)
        val newest = d.listFiles()?.filter { it.name.startsWith("worker_") }?.maxByOrNull { it.lastModified() }
        val wLines = if (newest != null)
            tail(newest, 8).map { "[w" + newest.name.replace(Regex("[^0-9]"), "") + "] " + it.take(110) }
        else emptyList()
        val all = (runLines + wLines).filter { it.isNotBlank() }.takeLast(16)
        logView.text = if (all.isEmpty()) "engine band hai — START dabao" else all.joinToString("\n")
    }

    private fun refreshReady() {
        val root = Shell.run("id -u").trim() == "0"
        val env = Shell.run("command -v node >/dev/null && echo n; command -v chromium >/dev/null && echo c")
        val hasNode = env.contains("n")
        val hasChrome = env.contains("c")
        if (root && hasNode && hasChrome) {
            readyChip.text = "● READY"
            readyChip.setTextColor(OK)
            readyChip.background = box(0x22000000, 20, OK, 1)
            diag.visibility = View.GONE
            rootTile.text = "ROOT"
            rootTile.setTextColor(OK)
        } else {
            readyChip.text = if (!root) "● NO ROOT" else "● ENV"
            readyChip.setTextColor(WARN)
            readyChip.background = box(0x22000000, 20, WARN, 1)
            diag.visibility = View.VISIBLE
            diagText.text = when {
                !root -> "Root chahiye. Magisk → Superuser → SwarmGrid ON."
                !hasNode || !hasChrome -> "Termux packages missing. Settings → Copy Termux setup."
                else -> "env check karo."
            }
            rootTile.text = if (root) "ROOT" else "NO"
            rootTile.setTextColor(if (root) OK else BAD)
        }
    }

    private fun refreshActivity() {
        val f = File(dir(), "log.jsonl")
        if (!f.exists()) { stats.text = "abhi koi session nahi"; actLog.text = ""; return }
        val lines = tail(f, 400)
        var ok = 0; var bad = 0; var err = 0; var views = 0L; var ads = 0L
        for (l in lines) {
            if (l.contains("\"invalid\":false")) ok++
            if (l.contains("\"invalid\":true")) bad++
            if (l.contains("\"err\":")) err++
            Regex("\"viewable\":(\\d+)").find(l)?.let { views += it.groupValues[1].toLong() }
            Regex("\"ads\":(\\d+)").find(l)?.let { ads += it.groupValues[1].toLong() }
        }
        val done = ok + bad
        stats.text = "sessions: " + lines.size + " · ok: " + ok + " · invalid: " + bad + " · err: " + err +
            "\nvalid-view: " + (views / 1000) + "s · avg ads: " + (if (done > 0) ads / done else 0)
        actLog.text = lines.takeLast(60).joinToString("\n")
    }

    private fun open(u: String) {
        try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u))) } catch (e: Exception) { toast("browser nahi mila") }
    }

    private fun toast(s: String) = Toast.makeText(this, s, Toast.LENGTH_SHORT).show()
}
KOT

echo "== check =="
grep -n 'xbin:' app/src/main/java/ai/venice/swarmgrid/Shell.kt
grep -c 'lateinit' app/src/main/java/ai/venice/swarmgrid/MainActivity.kt
node --check app/src/main/assets/worker.js

sed -i 's/versionCode = [0-9]*/versionCode = 10/; s/versionName = "[^"]*"/versionName = "3.7"/' app/build.gradle.kts
git add -A
git commit -qm "fix: escape \$PATH in Shell.kt (compile error), UI v3.7 with presets + proxy field"
git push
echo PUSH_DONE
