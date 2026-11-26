package ai.venice.swarmgrid

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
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

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        Shell.install(this)
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)

        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; setPadding(40, 90, 40, 40)
        }

        box.addView(TextView(this).apply {
            text = "Links — ek line = ek URL\n" +
                   "https:// = apni site (ads)\n" +
                   "L|https:// = shortener link (steps khud poore honge)\n" +
                   "S|https:// = smartlink\n" +
                   "D|https:// = direct link"
            textSize = 13f
        })
        links = EditText(this).apply {
            minLines = 5
            hint = "https://tumhari-site.com/page"
            val f = File(Shell.dir(this@MainActivity), "links.txt")
            if (f.exists()) setText(f.readText())
        }
        box.addView(links)

        nLabel = TextView(this).apply { text = "Instances: 6"; textSize = 14f }
        box.addView(nLabel)
        nVal = SeekBar(this).apply {
            max = 6; progress = 2
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) { nLabel.text = "Instances: ${p + 4}" }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        box.addView(nVal)

        mode = Spinner(this).apply {
            adapter = ArrayAdapter(this@MainActivity, android.R.layout.simple_spinner_dropdown_item,
                arrayOf("NORMAL — safe, 700/hr", "TURBO — 1200/hr", "BURST — 2000/hr, phone garam"))
            setSelection(2)
        }
        box.addView(mode)

        burst = Switch(this).apply { text = "Parallel tabs (PAR=2)"; isChecked = true }
        box.addView(burst)

        box.addView(Button(this).apply {
            text = "ROOT + ENV CHECK"
            setOnClickListener { log.text = Shell.run("bash ${Shell.dir(this@MainActivity).path}/check_env.sh") }
        })
        box.addView(Button(this).apply {
            text = "BATTERY EXEMPT"
            setOnClickListener {
                startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName")))
            }
        })
        box.addView(Button(this).apply {
            text = "AUTOPILOT START"
            setOnClickListener {
                File(Shell.dir(this@MainActivity), "links.txt").writeText(links.text.toString().trim())
                val i = Intent(this@MainActivity, Engine::class.java)
                i.putExtra("n", nVal.progress + 4)
                i.putExtra("mode", mode.selectedItemPosition)
                i.putExtra("par", if (burst.isChecked) 2 else 1)
                startForegroundService(i)
                log.text = "START — 25s baad LOG dabao"
            }
        })
        box.addView(Button(this).apply {
            text = "STOP"
            setOnClickListener {
                stopService(Intent(this@MainActivity, Engine::class.java)); log.text = "STOP"
            }
        })
        box.addView(Button(this).apply {
            text = "LOG (tail)"
            setOnClickListener {
                val d = Shell.dir(this@MainActivity).path
                log.text = Shell.run("tail -n 15 $d/run.log; echo '--- stats ---'; tail -n 30 $d/log.jsonl")
            }
        })

        log = TextView(this).apply { textSize = 11f; setTextIsSelectable(true) }
        box.addView(log, LinearLayout.LayoutParams(-1, 0, 1f))

        setContentView(ScrollView(this).apply { isFillViewport = true; addView(box) })
        log.text = Shell.run("id")
    }
}
