package dev.vinaybyte.debugandroid.cli

import java.io.File

@Suppress("MagicNumber")
object DaemonConfig {
    const val HOST = "127.0.0.1"
    var PORT = 9876
    const val BACKLOG = 50
    val logFile: File = defaultLogFile()

    fun defaultLogFile(): File {
        val homeDir = System.getenv("HOME") ?: System.getProperty("user.home")
        val debugAndroidDir = File(homeDir, ".debug-android")
        return File(debugAndroidDir, "daemon.log")
    }
}
