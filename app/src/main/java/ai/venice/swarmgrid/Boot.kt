package ai.venice.swarmgrid

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.io.File

class Boot : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.action != Intent.ACTION_BOOT_COMPLETED) return
        val l = File(Shell.dir(c), "links.txt")
        if (!l.exists() || l.readText().isBlank()) return
        if (!Shell.hasRoot()) return
        val n = (Shell.memMb() / 700).coerceIn(2, 16)
        c.startForegroundService(Intent(c, Engine::class.java)
            .putExtra("action", "start").putExtra("n", n)
            .putExtra("mode", 2).putExtra("par", if (Shell.memMb() > 5000) 2 else 1))
    }
}
