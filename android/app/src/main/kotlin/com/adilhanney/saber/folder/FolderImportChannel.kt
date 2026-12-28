package com.adilhanney.saber.folder

import android.content.Context
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.OperationCanceledException
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.system.ErrnoException
import android.system.OsConstants
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * Lists and copies the files of a folder that the user picked with the
 * Storage Access Framework, see lib/data/import/import_files.dart.
 */
class FolderImportChannel(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val resolver = context.contentResolver
    private val channel = MethodChannel(messenger, "com.adilhanney.saber/folder_import")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()

    /** Cancels the running call, if any. Only used on the main thread. */
    private var signal = CancellationSignal()

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        signal.cancel()
        executor.shutdown()
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "list" -> run(result) { signal ->
                list(
                    Uri.parse(call.argument<String>("uri")!!),
                    call.argument<Int>("maxFiles")!!,
                    call.argument<Int>("maxDepth")!!,
                    signal,
                )
            }
            "copy" -> run(result) { signal ->
                copy(
                    Uri.parse(call.argument<String>("uri")!!),
                    File(call.argument<String>("output")!!),
                    signal,
                )
                null
            }
            "cancel" -> {
                signal.cancel()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Runs [work] in the background, and sends its result or error. */
    private fun run(result: MethodChannel.Result, work: (CancellationSignal) -> Any?) {
        val newSignal = CancellationSignal()
        signal = newSignal
        executor.execute {
            try {
                val value = work(newSignal)
                mainHandler.post { result.success(value) }
            } catch (e: Exception) {
                // Providers can throw any exception
                mainHandler.post { result.error(errorCode(e), e.message, null) }
            }
        }
    }

    private fun errorCode(e: Exception): String {
        if (e is OperationCanceledException) return "cancelled"
        val cause = e.cause
        if (cause is ErrnoException && cause.errno == OsConstants.ENOSPC) return "noSpace"
        return "unreadable"
    }

    private class Folder(val documentId: String, val path: List<String>)

    private fun list(
        tree: Uri,
        maxFiles: Int,
        maxDepth: Int,
        signal: CancellationSignal,
    ): Map<String, Any?> {
        val rootId = DocumentsContract.getTreeDocumentId(tree)
        val files = mutableListOf<Map<String, Any?>>()
        // A broken provider could list a folder inside itself
        val seen = mutableSetOf(rootId)
        val folders = ArrayDeque(listOf(Folder(rootId, emptyList())))
        var truncated = false

        while (folders.isNotEmpty() && !truncated) {
            signal.throwIfCanceled()
            val folder = folders.removeFirst()
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, folder.documentId)
            val cursor = try {
                resolver.query(children, CHILD_COLUMNS, null, null, null, signal)
            } catch (e: OperationCanceledException) {
                throw e
            } catch (e: Exception) {
                // The other folders may still be readable
                if (folder.documentId == rootId) throw e
                null
            }
            if (cursor == null && folder.documentId == rootId) {
                throw FileNotFoundException("The folder can't be listed")
            }
            cursor?.use {
                while (it.moveToNext()) {
                    val id = it.getString(0) ?: continue
                    val name = it.getString(1) ?: continue
                    if (name.startsWith(".")) continue
                    if (it.getString(2) == Document.MIME_TYPE_DIR) {
                        if (folder.path.size < maxDepth && seen.add(id)) {
                            folders.addLast(Folder(id, folder.path + name))
                        }
                    } else if (files.size >= maxFiles) {
                        truncated = true
                        break
                    } else {
                        files += mapOf(
                            "name" to name,
                            "uri" to DocumentsContract.buildDocumentUriUsingTree(tree, id).toString(),
                            "folder" to folder.path,
                        )
                    }
                }
            }
        }
        return mapOf(
            "name" to displayName(tree, rootId, signal),
            "files" to files,
            "truncated" to truncated,
        )
    }

    private fun displayName(tree: Uri, documentId: String, signal: CancellationSignal): String? {
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, documentId)
        return try {
            resolver.query(uri, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null, signal)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
        } catch (e: OperationCanceledException) {
            throw e
        } catch (e: Exception) {
            null
        }
    }

    /** The document is only read. [output] is deleted if copying fails. */
    private fun copy(uri: Uri, output: File, signal: CancellationSignal) {
        try {
            val input = resolver.openInputStream(uri)
                ?: throw FileNotFoundException("The file can't be opened")
            input.use {
                FileOutputStream(output).use { out ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        signal.throwIfCanceled()
                        val count = input.read(buffer)
                        if (count < 0) break
                        out.write(buffer, 0, count)
                    }
                }
            }
        } catch (e: Exception) {
            output.delete()
            throw e
        }
    }

    companion object {
        private val CHILD_COLUMNS = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
        )
    }
}
