package com.adilhanney.saber.word

import android.app.Service
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.Process
import android.os.RemoteException
import java.io.File
import java.util.concurrent.Executors

/**
 * Runs the Word engine in the ":word" process (see AndroidManifest.xml),
 * so that a native crash doesn't close the app.
 *
 * [WordConverterChannel] is the only client. It uses one process per conversion.
 */
class WordConversionService : Service() {
    private val executor = Executors.newSingleThreadExecutor()

    private val requests = Messenger(Handler(Looper.getMainLooper()) { message ->
        onRequest(message)
        true
    })

    override fun onBind(intent: Intent): IBinder = requests.binder

    /** The client has finished, cancelled, or died: stop the engine. */
    override fun onUnbind(intent: Intent): Boolean {
        Process.killProcess(Process.myPid())
        return false
    }

    private fun onRequest(message: Message) {
        if (message.what != MSG_CONVERT) return
        // [message] is recycled after this method returns, so read it now
        val client = message.replyTo ?: return
        val input = message.data.getString(KEY_INPUT) ?: return
        val output = message.data.getString(KEY_OUTPUT) ?: return

        reply(client, MSG_STARTED)
        executor.execute {
            try {
                val outputFile = File(output)
                LibreOfficeEngine(applicationContext).convertToPdf(File(input), outputFile)
                check(outputFile.length() > 0) { "The engine produced no output" }
                reply(client, MSG_SUCCEEDED)
            } catch (e: UnsupportedOperationException) {
                reply(client, MSG_UNSUPPORTED, e.toString())
            } catch (e: Throwable) {
                reply(client, MSG_FAILED, e.toString(), (e as? ConversionException)?.code)
            }
        }
    }

    private fun reply(client: Messenger, what: Int, error: String? = null, code: String? = null) {
        val message = Message.obtain(null, what)
        message.data = Bundle().apply {
            putString(KEY_ERROR, error)
            putString(KEY_CODE, code)
        }
        try {
            client.send(message)
        } catch (e: RemoteException) {
            // The app process is gone, so there's nobody to tell
        }
    }

    companion object {
        const val MSG_CONVERT = 1
        const val MSG_STARTED = 2
        const val MSG_SUCCEEDED = 3
        const val MSG_UNSUPPORTED = 4
        const val MSG_FAILED = 5

        const val KEY_INPUT = "input"
        const val KEY_OUTPUT = "output"
        const val KEY_ERROR = "error"
        const val KEY_CODE = "code"
    }
}
