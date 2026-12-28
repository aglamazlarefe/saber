package com.adilhanney.saber

import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Starts and stops McpForegroundService for lib/data/mcp/mcp_service.dart. */
class McpServiceChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "com.adilhanney.saber/mcp_service")

    init {
        channel.setMethodCallHandler(this)
        // The notification's "Turn off" button asks the app to stop the server.
        McpForegroundService.onStopRequested = {
            channel.invokeMethod("stopRequested", null)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                ContextCompat.startForegroundService(
                    context,
                    Intent(context, McpForegroundService::class.java)
                )
                result.success(null)
            }
            "stop" -> {
                context.stopService(Intent(context, McpForegroundService::class.java))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        // The server runs in the Flutter engine, which is going away.
        context.stopService(Intent(context, McpForegroundService::class.java))
        McpForegroundService.onStopRequested = null
        channel.setMethodCallHandler(null)
    }
}
