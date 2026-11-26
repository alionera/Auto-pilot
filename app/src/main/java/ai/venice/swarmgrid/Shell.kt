package ai.venice.swarmgrid

import android.content.Context
import java.io.File

object Shell {
    private val SUS = arrayOf(
        "/system/bin/su", "/system/xbin/su", "/sbin/su",
        "/debug_ramdisk/su", "/data/adb/magisk/su", "su"
    )
    private val ENVP = "export PATH=/data/data/com.termux/files/usr/bin:/system/bin:/system/xbin:\$PATH; "

    fun dir(c: Context) = File(c.filesDir, "sg").apply { mkdirs() }

    fun install(c: Context) {
        val d = dir(c)
        c.assets.list("")?.filter { it.endsWith(".sh") || it.endsWith(".js") }?.forEach {
            File(d, it).writeText(c.assets.open(it).bufferedReader().readText())
        }
        val lf = File(d, "links.txt")
        if (!lf.exists()) lf.writeText("")
    }

    fun hasRoot(): Boolean = SUS.any { File(it).canExecute() }

    fun run(cmd: String): String {
        for (s in SUS) {
            try {
                val p = Runtime.getRuntime().exec(arrayOf(s, "-c", ENVP + cmd))
                val out = p.inputStream.bufferedReader().readText()
                val err = p.errorStream.bufferedReader().readText()
                p.waitFor()
                if (out.isNotBlank() || err.isNotBlank()) return out + err
                return "(no output)"
            } catch (_: Exception) { }
        }
        try {
            val p = Runtime.getRuntime().exec(arrayOf("/system/bin/sh", "-c", ENVP + cmd))
            return p.inputStream.bufferedReader().readText() + p.errorStream.bufferedReader().readText()
        } catch (e: Exception) { return "root nahi: \${e.message}" }
    }

    fun runAsync(cmd: String) {
        for (s in SUS) {
            try { Runtime.getRuntime().exec(arrayOf(s, "-c", ENVP + cmd)); return } catch (_: Exception) { }
        }
        try { Runtime.getRuntime().exec(arrayOf("/system/bin/sh", "-c", ENVP + cmd)) } catch (_: Exception) { }
    }
}
