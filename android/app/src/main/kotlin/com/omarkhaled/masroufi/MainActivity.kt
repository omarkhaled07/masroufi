package com.omarkhaled.masroufi

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Bridges the Dart budget store to a JSON file in the app's private storage and
 * keeps the home-screen widget in sync. No network, no account.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "com.omarkhaled.masroufi/store"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(readText(dataFile(BUDGET_FILE)))
                    "save" -> {
                        val body = call.arguments as? String
                        if (body == null) {
                            result.error("bad_args", "expected a string", null)
                        } else {
                            writeText(dataFile(BUDGET_FILE), body)
                            result.success(true)
                        }
                    }
                    "updateWidget" -> {
                        val body = call.arguments as? String
                        if (body == null) {
                            result.error("bad_args", "expected a string", null)
                        } else {
                            writeText(dataFile(WIDGET_FILE), body)
                            BudgetWidgetProvider.refreshAll(this)
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun dataFile(name: String) = File(filesDir, name)

    private fun readText(file: File): String? =
        if (file.exists()) file.readText(Charsets.UTF_8) else null

    private fun writeText(file: File, body: String) {
        val tmp = File(file.parentFile, file.name + ".tmp")
        tmp.writeText(body, Charsets.UTF_8)
        if (file.exists()) file.delete()
        tmp.renameTo(file)
    }

    companion object {
        const val BUDGET_FILE = "budget.json"
        const val WIDGET_FILE = "widget.json"
    }
}
