package ai.venice.swarmgrid

import android.app.*
import android.content.Intent
import android.os.*
import java.io.File

class Engine : Service() {
    private var wake: PowerManager.WakeLock? = null
    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(i: Intent?, f: Int, s: Int): Int {
        val n = i?.getIntExtra("n", 6) ?: 6
        val m = i?.getIntExtra("mode", 2) ?: 2
        val par = i?.getIntExtra("par", 2) ?: 2
        val dir = Shell.dir(this)
        val env = when (m) {
            0 -> "N=$n\nPAR=$par\nDWELL_MIN=25\nDWELL_MAX=60\nMAX_TEMP=42\nDUTY_OFF=10\nMODE=normal\n"
            1 -> "N=$n\nPAR=$par\nDWELL_MIN=12\nDWELL_MAX=25\nMAX_TEMP=46\nDUTY_OFF=8\nMODE=turbo\n"
            else -> "N=$n\nPAR=$par\nDWELL_MIN=8\nDWELL_MAX=14\nMAX_TEMP=48\nDUTY_OFF=10\nMODE=burst\n"
        }
        File(dir, "sg.env").writeText(env)

        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("sg", "SwarmGrid", NotificationManager.IMPORTANCE_LOW))
        val note = Notification.Builder(this, "sg")
            .setContentTitle("SwarmGrid autopilot")
            .setContentText("$n x PAR$par — mode $m")
            .setSmallIcon(android.R.drawable.stat_sys_upload).build()
        startForeground(1, note, android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)

        wake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sg:engine").apply { acquire() }

        Shell.runAsync("dumpsys deviceidle disable")
        Shell.runAsync("nohup bash ${dir.path}/start.sh > ${dir.path}/run.log 2>&1 &")
        return START_STICKY
    }

    override fun onDestroy() {
        Shell.runAsync("pkill -f runner.sh; pkill -f worker.js; sleep 1; pkill -f chromium; pkill -f chrome_crashpad")
        Shell.runAsync("bash ${Shell.dir(this).path}/turbo_off.sh")
        wake?.release(); super.onDestroy()
    }
}
