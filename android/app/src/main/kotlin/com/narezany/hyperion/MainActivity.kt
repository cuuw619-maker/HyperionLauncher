package com.narezany.hyperion

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.InputStreamReader

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.narezany.hyperion/root"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "su" -> {
                        val cmd = call.argument<String>("cmd") ?: ""
                        Thread {
                            val res = runSu(cmd)
                            runOnUiThread { result.success(res) }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun runSu(command: String): Map<String, Any> {
        return try {
            val process = Runtime.getRuntime().exec(arrayOf("su", "-c", command))
            val out = BufferedReader(InputStreamReader(process.inputStream)).readText()
            val err = BufferedReader(InputStreamReader(process.errorStream)).readText()
            val code = process.waitFor()
            val combined = (out + "\n" + err).trim()
            mapOf("code" to code, "out" to combined)
        } catch (e: Exception) {
            mapOf("code" to -1, "out" to ("su failed: " + e.message))
        }
    }

    // A launcher should not "go back" to nothing.
    override fun onBackPressed() {
        // swallow back press on home screen
    }
}
