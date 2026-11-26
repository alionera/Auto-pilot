package ai.venice.swarmgrid

import android.content.Context
import java.io.File

object Shell {
    fun dir(c: Context) = File(c.filesDir, "sg").apply { mkdirs() }

    fun install(c: Context) {
        val d = dir(c)
        c.assets.list("")?.filter { it.endsWith(".sh") || it.endsWith(".js") }?.forEach {
            File(d, it).writeText(c.assets.open(it).bufferedReader().readText())
        }
        val lf = File(d, "links.txt")
        if (!lf.exists()) lf.writeText("")
    }

    fun run(cmd: String): String = try {
        val p = Runtime.getRuntime().exec(arrayOf("su", "-c", cmd))
        val out = p.inputStream.bufferedReader().readText()
        val err = p.errorStream.bufferedReader().readText()
        (out + err).ifBlank { "(no output)" }
    } catch (e: Exception) { "root nahi: ${e.message}" }

    fun runAsync(cmd: String) {
        try { Runtime.getRuntime().exec(arrayOf("su", "-c", cmd)) } catch (_: Exception) {}
    }
}
