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

    fun workers(): Int = try {
        run("ps -A | grep -E 'node worker[.]js' | grep -v grep | wc -l").trim().toIntOrNull() ?: 0
    } catch (e: Exception) { 0 }

    fun temp(): Int = try {
        File("/sys/class/thermal").listFiles()
            ?.mapNotNull { z -> File(z, "temp").takeIf { it.exists() }
                ?.let { runCatching { it.readText().trim().toInt() }.getOrNull() } }
            ?.maxOrNull()?.div(1000) ?: 0
    } catch (e: Exception) { 0 }
}
