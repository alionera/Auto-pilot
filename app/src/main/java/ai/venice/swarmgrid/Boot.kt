package ai.venice.swarmgrid

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class Boot : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent?) {
        if (i?.action == Intent.ACTION_BOOT_COMPLETED)
            c.startForegroundService(Intent(c, Engine::class.java).putExtra("mode", 2))
    }
}
