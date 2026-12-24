package com.gamemaxxing.blocks

import android.app.ActivityManager
import android.app.AlertDialog
import android.app.ApplicationExitInfo
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import android.widget.ScrollView
import android.widget.TextView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import java.io.File
import java.util.Date

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        CloudSave(this, messenger)
        Phone(this, messenger)
    }

    override fun onResume() {
        super.onResume()
        // The volume buttons change the game's sound, also while it is silent.
        volumeControlStream = AudioManager.STREAM_MUSIC
        stayAwake()
    }

    override fun onUserInteraction() {
        super.onUserInteraction()
        stayAwake()
    }

    /**
     * Thinking is part of the game. Many phones go dark after 15 or 30 seconds;
     * here that waits until two minutes after the last touch.
     */
    private fun stayAwake() {
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        val view = window.decorView
        view.removeCallbacks(letSleep)
        if (window.attributes.flags and flag == 0) window.addFlags(flag)
        view.postDelayed(letSleep, 2 * 60_000L)
    }

    private val letSleep = Runnable {
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            if (isTestVersion()) collectCrashReport()?.let(::showCrashReport)
        } catch (_: Throwable) {
            // Diagnostics must never stop the game from starting.
        }
    }

    /**
     * With Google's test ads in it, this is not the version from the store. Only
     * testers get to see what went wrong; for everybody else Crashlytics does it.
     */
    private fun isTestVersion(): Boolean = packageManager
        .getApplicationInfo(packageName, PackageManager.GET_META_DATA)
        .metaData?.getString("com.google.android.gms.ads.APPLICATION_ID")
        ?.startsWith("ca-app-pub-3940256099942544") ?: false

    /** Crash details from the previous run, or null if it ended normally. */
    private fun collectCrashReport(): String? {
        val parts = mutableListOf<String>()

        val file = File(filesDir, GameApplication.CRASH_FILE)
        if (file.exists()) {
            parts += file.readText()
            file.delete()
        }

        // Android 11+ also remembers native crashes, freezes (ANR) and crashes
        // from older installs of this app.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val prefs = getSharedPreferences("crash_reporter", MODE_PRIVATE)
            val lastSeen = prefs.getLong("lastSeen", 0)
            val am = getSystemService(ActivityManager::class.java)
            val infos = am.getHistoricalProcessExitReasons(packageName, 0, 5)
            val interesting = setOf(
                ApplicationExitInfo.REASON_CRASH,
                ApplicationExitInfo.REASON_CRASH_NATIVE,
                ApplicationExitInfo.REASON_ANR,
                ApplicationExitInfo.REASON_INITIALIZATION_FAILURE,
            )
            for (info in infos) {
                if (info.timestamp <= lastSeen || info.reason !in interesting) continue
                parts += "Exit reason ${info.reason} at ${Date(info.timestamp)}\n${info.description ?: ""}"
            }
            val newest = infos.maxOfOrNull { it.timestamp } ?: lastSeen
            prefs.edit().putLong("lastSeen", maxOf(newest, lastSeen)).apply()
        }

        if (parts.isEmpty()) return null
        return "Device: ${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} " +
            "(API ${Build.VERSION.SDK_INT}), ABIs ${Build.SUPPORTED_ABIS.joinToString()}\n\n" +
            parts.joinToString("\n\n").take(6000)
    }

    private fun showCrashReport(report: String) {
        val text = TextView(this).apply {
            this.text = report
            setTextIsSelectable(true)
            textSize = 11f
            setPadding(48, 24, 48, 24)
        }
        AlertDialog.Builder(this)
            .setTitle("Blox! closed unexpectedly last time")
            .setView(ScrollView(this).apply { addView(text) })
            .setPositiveButton("Share report") { _, _ ->
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, report)
                }
                startActivity(Intent.createChooser(send, "Share crash report"))
            }
            .setNegativeButton("Close", null)
            .show()
    }
}
