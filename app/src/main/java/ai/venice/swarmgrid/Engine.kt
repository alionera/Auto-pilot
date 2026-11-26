package ai.venice.swarmgrid

import android.app.*
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.*
import java.io.File

class Engine : Service() {
    private var wake: PowerManager.WakeLock? = null
    override fun onBind(i: Intent?): IBinder? = null

    private fun note(t: String, b: String): Notification =
        Notification.Builder(this, "sg").setContentTitle(t).setContentText(b)
            .setSmallIcon(android.R.drawable.stat_sys_upload).setOngoing(true).build()

    private fun fg(n: Notification) {
        if (Build.VERSION.SDK_INT >= 34) startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else startForeground(1, n)
    }

    override fun onStartCommand(i: Intent?, f: Int, s: Int): Int {
        val dir = Shell.dir(this)
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("sg", "SwarmGrid", NotificationManager.IMPORTANCE_LOW))
        val act = i?.getStringExtra("action") ?: "start"

        if (act == "reset") {
            fg(note("SwarmGrid", "reset..."))
            hardReset(dir); wake?.release(); wake = null
            stopForeground(true); stopSelf(); return START_NOT_STICKY
        }
        if (act == "pause") {
            fg(note("SwarmGrid paused", "workers band"))
            File(dir, "paused").writeText("1")
            Shell.runAsync("pkill -f 'worker[.]js'"); return START_STICKY
        }
        if (act == "resume") {
            fg(note("SwarmGrid chalu", "workers wapas"))
            File(dir, "paused").delete()
            Shell.runAsync("pgrep -f 'runner[.]sh' >/dev/null || (nohup bash ${dir.path}/start.sh > ${dir.path}/run.log 2>&1 &)")
            return START_STICKY
        }

        val mb = Shell.memMb()
        val maxN = (mb / 700).coerceIn(2, 16)
        val n = (i?.getIntExtra("n", 6) ?: 6).coerceIn(2, maxN)
        val m = i?.getIntExtra("mode", 2) ?: 2
        val par = if (mb < 5000) 1 else (i?.getIntExtra("par", 2) ?: 2).coerceIn(1, 2)
        val proxy = i?.getStringExtra("proxy")?.trim() ?: ""
        val env = when (m) {
            0 -> "N=$n\nPAR=$par\nDWELL_MIN=25\nDWELL_MAX=60\nTICKS_MIN=3\nTICKS_MAX=6\nMAX_TEMP=42\nDUTY_OFF=10\nMODE=normal\n"
            1 -> "N=$n\nPAR=$par\nDWELL_MIN=12\nDWELL_MAX=25\nTICKS_MIN=3\nTICKS_MAX=5\nMAX_TEMP=46\nDUTY_OFF=8\nMODE=turbo\n"
            3 -> "N=$n\nPAR=$par\nDWELL_MIN=5\nDWELL_MAX=9\nTICKS_MIN=2\nTICKS_MAX=3\nMAX_TEMP=50\nDUTY_OFF=6\nMODE=rush\n"
            else -> "N=$n\nPAR=$par\nDWELL_MIN=8\nDWELL_MAX=14\nTICKS_MIN=3\nTICKS_MAX=6\nMAX_TEMP=48\nDUTY_OFF=10\nMODE=burst\n"
        } + "PROXY=$proxy\n"
        File(dir, "sg.env").writeText(env)
        File(dir, "paused").delete()
        fg(note("SwarmGrid autopilot", "$n x PAR$par · mode $m · RAM ${mb}MB"))
        if (wake == null) wake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sg:engine").apply { acquire() }
        Shell.runAsync("dumpsys deviceidle disable")
        Shell.runAsync("pkill -f 'runner[.]sh'; pkill -f 'worker[.]js'")
        Shell.runAsync("nohup bash ${dir.path}/start.sh > ${dir.path}/run.log 2>&1 &")
        return START_STICKY
    }

    private fun hardReset(dir: File) {
        Shell.runAsync("pkill -f 'runner[.]sh'; pkill -f 'worker[.]js'; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        for (i in 1..16) Shell.runAsync("ip netns del sg$i; ip link del v$i")
        dir.listFiles()?.filter {
            it.name.startsWith("log.jsonl") || it.name.startsWith("run.log") ||
            it.name.startsWith("state_") || it.name.startsWith("jar_") || it.name.startsWith("worker_")
        }?.forEach { it.delete() }
        File(dir, "paused").delete()
        Shell.runAsync("bash ${dir.path}/turbo_off.sh")
    }

    override fun onDestroy() {
        Shell.runAsync("pkill -f 'runner[.]sh'; pkill -f 'worker[.]js'; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        Shell.runAsync("bash ${Shell.dir(this).path}/turbo_off.sh")
        wake?.release(); super.onDestroy()
    }
}
