package com.adilhanney.saber.word

import android.content.Context
import android.net.Uri
import org.libreoffice.kit.Document
import org.libreoffice.kit.LibreOfficeKit
import org.libreoffice.kit.Office
import java.io.File
import java.io.IOException
import java.util.Properties
import java.util.zip.ZipFile

/** A failure with an error code for lib/data/word_converter.dart. */
class ConversionException(val code: String, message: String) : IOException(message)

/**
 * DOC/DOCX to PDF with the LibreOffice engine. Offline.
 *
 * The engine files are added at build time, see android/app/build.gradle.kts.
 *
 * Loads ~200 MB of native code and can crash on hostile input, so it is only
 * used inside the ":word" process, see [WordConversionService].
 * LibreOfficeKit must be used from one background thread.
 */
class LibreOfficeEngine(context: Context) {
    private val app = context.applicationContext

    /** Converts a DOC or DOCX file to PDF. Blocks, and throws on failure. */
    fun convertToPdf(input: File, output: File) {
        check(input.isFile) { "Input file is missing" }
        validate(input)
        output.delete() // never leave an earlier result behind a failure
        output.parentFile?.mkdirs()
        requireFreeSpace(MIN_FREE_BYTES)

        val office = office(app)
        val partial = File(output.path + ".part")
        partial.delete()
        // Uri.fromFile percent-encodes spaces and non-ASCII names.
        val url = Uri.fromFile(input).toString()
        // Without this callback an encrypted .doc fails with a meaningless message.
        var passwordAsked = false
        office.setMessageCallback { signal, _ ->
            if (signal == Document.CALLBACK_DOCUMENT_PASSWORD) {
                passwordAsked = true
                office.setDocumentPassword(url, null) // cancel
            }
        }
        val document = office.documentLoad(url) ?: throw if (passwordAsked) {
            passwordProtected()
        } else {
            ConversionException("corrupt", "Could not open document: ${office.error}")
        }
        try {
            document.saveAs(Uri.fromFile(partial).toString(), "pdf", "")
        } finally {
            document.destroy()
        }
        // saveAs reports nothing back to Java, so check the result itself.
        if (!isPdf(partial)) {
            partial.delete()
            requireFreeSpace(MIN_FREE_BYTES)
            throw IOException("PDF export failed: ${office.error}")
        }
        if (!partial.renameTo(output)) throw IOException("Could not write ${output.path}")
    }

    /** LibreOffice opens damaged files as plain text; reject those early. */
    private fun validate(input: File) {
        val head = ByteArray(8)
        val read = input.inputStream().use { it.read(head) }
        val zip = read >= 4 && head[0] == 'P'.code.toByte() && head[1] == 'K'.code.toByte()
        val ole = read >= 8 && head.contentEquals(OLE_MAGIC)
        // An encrypted DOCX is an OLE file with this stream
        if (ole && contains(input, directoryEntry("EncryptedPackage"))) {
            throw passwordProtected()
        }
        // A real .doc has a "WordDocument" stream; without it LibreOffice imports garbage as text.
        if (ole && !contains(input, "WordDocument".toByteArray(Charsets.UTF_16LE))) {
            throw damaged("Document is damaged or not a Word document")
        }
        if (zip) {
            val isWord = try {
                ZipFile(input).use { it.getEntry("word/document.xml") != null || it.getEntry("content.xml") != null }
            } catch (e: IOException) {
                throw damaged("Document is damaged (bad zip): ${e.message}")
            }
            if (!isWord) throw damaged("Not a Word document")
        } else if (input.extension.equals("docx", true) && !ole) {
            throw damaged("Document is damaged: not a DOCX file")
        } else if (read <= 0) {
            throw damaged("Document is empty")
        }
    }

    /**
     * The start of an OLE directory entry: the name padded to 64 bytes, then
     * its length. Unlike the name alone, this doesn't match the document's text.
     */
    private fun directoryEntry(name: String): ByteArray {
        val utf16 = name.toByteArray(Charsets.UTF_16LE)
        val entry = utf16.copyOf(66)
        entry[64] = (utf16.size + 2).toByte()
        return entry
    }

    private fun contains(file: File, bytes: ByteArray): Boolean {
        val needle = String(bytes, Charsets.ISO_8859_1)
        // The OLE directory can be anywhere; scan in overlapping chunks.
        file.inputStream().use { stream ->
            val buffer = ByteArray(1 shl 16)
            var tail = ""
            while (true) {
                val n = stream.read(buffer)
                if (n < 0) return false
                val chunk = tail + String(buffer, 0, n, Charsets.ISO_8859_1)
                if (needle in chunk) return true
                tail = chunk.takeLast(needle.length)
            }
        }
    }

    private fun isPdf(file: File): Boolean {
        if (file.length() < 100) return false
        val head = ByteArray(5)
        file.inputStream().use { it.read(head) }
        return String(head) == "%PDF-"
    }

    private fun passwordProtected() = ConversionException("encrypted", "Document is password protected")

    private fun damaged(message: String) = ConversionException("corrupt", message)

    private fun requireFreeSpace(bytes: Long) {
        val free = app.filesDir.usableSpace
        if (free < bytes) {
            throw ConversionException("noSpace", "Not enough free space: $free of $bytes bytes")
        }
    }

    /** LibreOfficeKit can only be started once per process. */
    private fun office(app: Context): Office {
        Companion.office?.let { return it }
        val root = File(app.filesDir, "libreoffice")
        unpack(root)
        LibreOfficeKit.putenv("SAL_LOK_OPTIONS=compact_fonts")
        LibreOfficeKit.init(app, root.absolutePath)
        if (!LibreOfficeKit.isInitialized()) throw IOException("LibreOffice failed to initialize")
        val handle = LibreOfficeKit.getLibreOfficeKitHandle()
            ?: throw IOException("LibreOffice failed to start")
        return Office(handle).also {
            it.setOptionalFeatures(Document.LOK_FEATURE_DOCUMENT_PASSWORD)
            Companion.office = it
        }
    }

    /**
     * Copies the files that native code cannot read from inside the APK.
     *
     * They are copied next to [root] and then renamed, so [root] is never
     * incomplete, even if the process is killed half way.
     */
    private fun unpack(root: File) {
        // Written at build time by the task which adds the engine
        val engine = Properties().apply {
            app.assets.open("libreoffice_engine.properties").use { load(it) }
        }
        @Suppress("DEPRECATION")
        val stamp = app.packageManager.getPackageInfo(app.packageName, 0)
            .let { "${engine.getProperty("sha256")}:${it.versionCode}:${it.lastUpdateTime}" }
        val marker = File(root, ".unpacked")
        if (marker.isFile && marker.readText() == stamp) return

        val staging = File(root.path + ".tmp")
        staging.deleteRecursively()
        root.deleteRecursively()
        requireFreeSpace(engine.getProperty("unpackBytes").toLong() + MIN_FREE_BYTES)
        copyAsset("unpack", staging)
        // The shipped fonts.conf hard-codes the viewer's package name.
        val conf = File(staging, "etc/fonts/fonts.conf")
        val cache = File(app.cacheDir, "fontconfig").absolutePath
        conf.writeText(
            conf.readText().replace(Regex("<cachedir>[^<]*</cachedir>"), "<cachedir>$cache</cachedir>"),
        )
        File(staging, marker.name).writeText(stamp)
        if (!staging.renameTo(root)) throw IOException("Could not unpack LibreOffice")
    }

    private fun copyAsset(path: String, target: File) {
        val children = app.assets.list(path).orEmpty()
        if (children.isEmpty()) {
            target.parentFile?.mkdirs()
            app.assets.open(path).use { from -> target.outputStream().use { from.copyTo(it) } }
        } else {
            children.forEach { copyAsset("$path/$it", File(target, it)) }
        }
    }

    private companion object {
        /** Kept free for LibreOffice's profile and the PDF. */
        const val MIN_FREE_BYTES = 50L * 1024 * 1024

        val OLE_MAGIC = byteArrayOf(
            0xD0.toByte(), 0xCF.toByte(), 0x11, 0xE0.toByte(),
            0xA1.toByte(), 0xB1.toByte(), 0x1A, 0xE1.toByte(),
        )

        var office: Office? = null
    }
}
