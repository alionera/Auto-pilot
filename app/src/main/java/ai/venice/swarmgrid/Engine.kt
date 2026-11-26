package ai.venice.swarmgrid

import android.app.*
import android.content.Intent
import android.os.*
import java.io.File

class Engine : Service() {
    private var wake: PowerManager.WakeLock? = null
    override fun onBind(i: Intent?): IBinder? = null

    private fun note(title: String, body: String): Notification =
        Notification.Builder(this, "sg")
            .setContentTitle(title).setContentText(body)
            .setSmallIcon(android.R.drawable.stat_sys_upload)
            .setOngoing(true).build()

    override fun onStartCommand(i: Intent?, f: Int, s: Int): Int {
        val dir = Shell.dir(this)
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("sg", "SwarmGrid", NotificationManager.IMPORTANCE_LOW))

        val act = i?.getStringExtra("action") ?: "start"

        if (act == "reset") {
            startForeground(1, note("SwarmGrid", "reset..."))
            hardReset(dir)
            wake?.release(); wake = null
            stopForeground(true); stopSelf()
            return START_NOT_STICKY
        }

        if (act == "pause") {
            startForeground(1, note("SwarmGrid paused", "kaam rukha hua hai"))
            File(dir, "paused").writeText("1")
            return START_STICKY
        }
        if (act == "resume") {
            startForeground(1, note("SwarmGrid", "chalu hai"))
            File(dir, "paused").delete()
            return START_STICKY
        }

        val n = i?.getIntExtra("n", 6) ?: 6
        val m = i?.getIntExtra("mode", 2) ?: 2
        val par = i?.getIntExtra("par", 2) ?: 2
        val env = when (m) {
            0 -> "N=$n\nPAR=$par\nDWELL_MIN=25\nDWELL_MAX=60\nMAX_TEMP=42\nDUTY_OFF=10\nMODE=normal\n"
            1 -> "N=$n\nPAR=$par\nDWELL_MIN=12\nDWELL_MAX=25\nMAX_TEMP=46\nDUTY_OFF=8\nMODE=turbo\n"
            else -> "N=$n\nPAR=$par\nDWELL_MIN=8\nDWELL_MAX=14\nMAX_TEMP=48\nDUTY_OFF=10\nMODE=burst\n"
        }
        File(dir, "sg.env").writeText(env)
        File(dir, "paused").delete()

        startForeground(1, note("SwarmGrid autopilot", "$n x PAR$par — mode $m"))
        if (wake == null) wake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sg:engine").apply { acquire() }

        Shell.runAsync("dumpsys deviceidle disable")
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js")
        Shell.runAsync("nohup bash \${dir.path}/start.sh > \${dir.path}/run.log 2>&1 &")
        return START_STICKY
    }

    private fun hardReset(dir: File) {
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        for (i in 1..10) Shell.runAsync("ip netns del sg$i; ip link del v$i")
        dir.listFiles()?.filter {
            it.name.startsWith("log.jsonl") || it.name.startsWith("run.log") ||
            it.name.startsWith("state_") || it.name.startsWith("jar_") || it.name.startsWith("worker_")
        }?.forEach { it.delete() }
        File(dir, "paused").delete()
        Shell.runAsync("bash \${dir.path}/turbo_off.sh")
    }

    override fun onDestroy() {
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        Shell.runAsync("bash \${Shell.dir(this).path}/turbo_off.sh")
        wake?.release(); super.onDestroy()
    }
}
