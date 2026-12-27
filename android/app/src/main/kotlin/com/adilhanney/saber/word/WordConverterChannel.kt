package com.adilhanney.saber.word

import android.app.ActivityManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.Process
import android.os.RemoteException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** The app side of Word conversion, see lib/data/word_converter.dart. */
class WordConverterChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "com.adilhanney.saber/word_converter")

    /** The conversion started through this channel, if it's still running. */
    private var conversion: Conversion? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "convertToPdf" -> convertToPdf(call, result)
            "cancel" -> {
                conversion?.finish("cancelled", "Cancelled by the user")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        conversion?.finish("cancelled", "The activity was closed")
        channel.setMethodCallHandler(null)
    }

    private fun convertToPdf(call: MethodCall, result: MethodChannel.Result) {
        val input = call.argument<String>("input")
        val output = call.argument<String>("output")
        if (input == null || output == null) {
            result.error("failed", "Missing input or output", null)
            return
        }
        if (running) {
            result.error("busy", "Another conversion is running", null)
            return
        }

        running = true
        val newConversion = Conversion(context, input, output) { code, message ->
            running = false
            conversion = null
            if (code == null) {
                result.success(null)
            } else {
                result.error(code, message, null)
            }
        }
        conversion = newConversion
        newConversion.start()
    }

    companion object {
        /** Shared by all engines, since there's only one ":word" process. */
        private var running = false
    }
}

/**
 * One conversion in a fresh ":word" process.
 *
 * Everything here runs on the main thread. [onDone] is called exactly once,
 * with a null code on success.
 */
private class Conversion(
    private val context: Context,
    private val input: String,
    private val output: String,
    private val onDone: (code: String?, message: String?) -> Unit,
) {
    private val handler = Handler(Looper.getMainLooper())
    private var connection: ServiceConnection? = null
    private var attempts = 0
    /** Whether the service has received the request. */
    private var started = false
    private var done = false

    private val replies = Messenger(Handler(Looper.getMainLooper()) { message ->
        onReply(message)
        true
    })

    fun start() {
        handler.postDelayed({ finish("timeout", "The conversion took too long") }, TIMEOUT_MS)
        connect()
    }

    fun finish(code: String?, message: String? = null) {
        if (done) return
        done = true
        handler.removeCallbacksAndMessages(null)
        // Look up the process before unbinding, which also makes it exit
        val pid = enginePid()
        unbind()
        if (pid != null) Process.killProcess(pid)
        onDone(code, message)
    }

    /** Waits for any previous engine process to die, then binds a new one. */
    private fun connect(checks: Int = 0) {
        if (done) return

        val oldPid = enginePid()
        if (oldPid != null && checks < 20) {
            Process.killProcess(oldPid)
            handler.postDelayed({ connect(checks + 1) }, 100)
            return
        }

        attempts++
        val newConnection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName, service: IBinder) {
                if (done || connection !== this) return
                send(this, service)
            }

            override fun onServiceDisconnected(name: ComponentName) = onProcessDied(this)

            override fun onBindingDied(name: ComponentName) = onProcessDied(this)
        }
        connection = newConnection

        val intent = Intent(context, WordConversionService::class.java)
        if (!context.bindService(intent, newConnection, Context.BIND_AUTO_CREATE)) {
            finish("failed", "Couldn't start the converter")
        }
    }

    private fun send(from: ServiceConnection, service: IBinder) {
        val request = Message.obtain(null, WordConversionService.MSG_CONVERT)
        request.data = Bundle().apply {
            putString(WordConversionService.KEY_INPUT, input)
            putString(WordConversionService.KEY_OUTPUT, output)
        }
        request.replyTo = replies
        try {
            Messenger(service).send(request)
        } catch (e: RemoteException) {
            onProcessDied(from)
        }
    }

    private fun onReply(message: Message) {
        if (done) return
        val error = message.data.getString(WordConversionService.KEY_ERROR)
        when (message.what) {
            WordConversionService.MSG_STARTED -> started = true
            WordConversionService.MSG_SUCCEEDED -> finish(null)
            WordConversionService.MSG_UNSUPPORTED -> finish("unsupported", error)
            WordConversionService.MSG_FAILED -> {
                finish(message.data.getString(WordConversionService.KEY_CODE) ?: "failed", error)
            }
        }
    }

    private fun onProcessDied(from: ServiceConnection) {
        if (done || connection !== from) return
        // Unbind so that Android doesn't restart the service by itself
        unbind()
        if (!started && attempts < 2) {
            // Probably the previous process was still dying when we bound
            handler.postDelayed({ connect() }, 500)
        } else {
            finish("crashed", "The converter process stopped")
        }
    }

    private fun unbind() {
        val oldConnection = connection ?: return
        connection = null
        try {
            context.unbindService(oldConnection)
        } catch (e: IllegalArgumentException) {
            // Not bound
        }
    }

    private fun enginePid(): Int? {
        val processName = "${context.packageName}:word"
        return context.getSystemService(ActivityManager::class.java)
            .runningAppProcesses
            ?.firstOrNull { it.processName == processName }
            ?.pid
    }

    companion object {
        private const val TIMEOUT_MS = 3 * 60 * 1000L
    }
}
