package com.adilhanney.saber.word

import android.content.Context
import java.io.File

/**
 * STUB: REPLACE THIS FILE with the real LibreOffice engine.
 *
 * Keep the class name, constructor and [convertToPdf] signature.
 * It is only used inside the ":word" process, see [WordConversionService].
 */
class LibreOfficeEngine(context: Context) {
    /** Converts a DOC or DOCX file to PDF. Blocks, and throws on failure. */
    fun convertToPdf(input: File, output: File) {
        throw UnsupportedOperationException("The Word engine is not included in this build")
    }
}
