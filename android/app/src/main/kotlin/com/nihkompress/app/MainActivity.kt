package com.nihkompress.app

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.cos.COSName
import com.tom_roush.pdfbox.multipdf.PDFMergerUtility
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.graphics.image.PDImageXObject
import com.tom_roush.pdfbox.text.PDFTextStripper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import kotlin.concurrent.thread
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.nihkompress.app/pdf_service"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Inisialisasi resource loader untuk PdfBox-Android
        PDFBoxResourceLoader.init(applicationContext)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "inspectPdf" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath == null) {
                        result.error("INVALID_ARGUMENT", "Path berkas tidak boleh kosong", null)
                        return@setMethodCallHandler
                    }

                    thread {
                        try {
                            val inspection = inspectPdfDocument(filePath)
                            runOnUiThread { result.success(inspection) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("INSPECT_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                "compressPdf" -> {
                    val filePath = call.argument<String>("filePath")
                    val outputPath = call.argument<String>("outputPath")
                    val preset = call.argument<String>("preset") ?: "medium"

                    if (filePath == null || outputPath == null) {
                        result.error("INVALID_ARGUMENT", "Path input dan output harus valid", null)
                        return@setMethodCallHandler
                    }

                    thread {
                        try {
                            val compressionResult = compressPdfDocument(filePath, outputPath, preset)
                            runOnUiThread { result.success(compressionResult) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("COMPRESS_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                "mergePdf" -> {
                    val filePaths = call.argument<List<String>>("filePaths")
                    val outputPath = call.argument<String>("outputPath")

                    if (filePaths == null || filePaths.isEmpty() || outputPath == null) {
                        result.error("INVALID_ARGUMENT", "Daftar berkas atau path output tidak valid", null)
                        return@setMethodCallHandler
                    }

                    thread {
                        try {
                            val mergeResult = mergePdfDocuments(filePaths, outputPath)
                            runOnUiThread { result.success(mergeResult) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("MERGE_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                "splitPdf" -> {
                    val filePath = call.argument<String>("filePath")
                    val outputPath = call.argument<String>("outputPath")
                    val pages = call.argument<List<Int>>("pages")

                    if (filePath == null || outputPath == null || pages == null || pages.isEmpty()) {
                        result.error("INVALID_ARGUMENT", "Argumen splitPdf tidak valid", null)
                        return@setMethodCallHandler
                    }

                    thread {
                        try {
                            val splitResult = splitPdfDocument(filePath, outputPath, pages)
                            runOnUiThread { result.success(splitResult) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SPLIT_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun inspectPdfDocument(filePath: String): Map<String, Any> {
        val file = File(filePath)
        val doc = PDDocument.load(file)
        var totalImages = 0
        var hasText = false

        try {
            val pageCount = doc.numberOfPages

            // Cek keberadaan teks yang dapat diseleksi (searchable text)
            try {
                val stripper = PDFTextStripper()
                stripper.startPage = 1
                stripper.endPage = Math.min(pageCount, 3)
                val sampleText = stripper.getText(doc)
                hasText = sampleText != null && sampleText.trim().isNotEmpty()
            } catch (_: Exception) {
                hasText = false
            }

            // Hitung stream gambar pada semua halaman
            for (page in doc.pages) {
                val resources = page.resources ?: continue
                for (name in resources.xObjectNames) {
                    val xObject = resources.getXObject(name)
                    if (xObject is PDImageXObject) {
                        totalImages++
                    }
                }
            }

            return mapOf(
                "filePath" to filePath,
                "fileSizeBytes" to file.length(),
                "pageCount" to pageCount,
                "embeddedImageCount" to totalImages,
                "hasSearchableText" to hasText,
                "isEncrypted" to doc.isEncrypted
            )
        } finally {
            doc.close()
        }
    }

    private fun compressPdfDocument(
        inputPath: String,
        outputPath: String,
        preset: String
    ): Map<String, Any> {
        val inputFile = File(inputPath)
        val originalBytes = inputFile.length()
        val doc = PDDocument.load(inputFile)

        var totalImagesFound = 0
        var totalImagesCompressed = 0
        var hasSearchableText = false

        // Parameter optimasi berdasarkan preset:
        // small: target max 1000px, JPEG 60%
        // medium: target max 1400px, JPEG 75%
        // large: target max 1800px, JPEG 85%
        val (maxDimension, jpegQuality) = when (preset.lowercase()) {
            "small" -> Pair(1000, 60)
            "large" -> Pair(1800, 85)
            else -> Pair(1400, 75) // medium default
        }

        try {
            val pageCount = doc.numberOfPages

            // Verifikasi teks tetap searchable
            try {
                val stripper = PDFTextStripper()
                val text = stripper.getText(doc)
                hasSearchableText = text != null && text.trim().isNotEmpty()
            } catch (_: Exception) {
                hasSearchableText = false
            }

            // Selective stream optimization: hanya ekstrak dan kompres gambar raster
            // Stream teks (/Contents), font, vektor, dan link TIDAK PERNAH dirasterisasi
            for (page in doc.pages) {
                val resources = page.resources ?: continue
                val xObjectNames = resources.xObjectNames ?: continue

                for (name in xObjectNames) {
                    val xObject = resources.getXObject(name)
                    if (xObject is PDImageXObject) {
                        totalImagesFound++
                        val originalBmp = xObject.image ?: continue

                        // Tentukan apakah perlu downscaling dimensi
                        val width = originalBmp.width
                        val height = originalBmp.height
                        val maxOriginal = Math.max(width, height)

                        val scaledBmp = if (maxOriginal > maxDimension) {
                            val ratio = maxDimension.toFloat() / maxOriginal.toFloat()
                            val targetW = (width * ratio).roundToInt().coerceAtLeast(1)
                            val targetH = (height * ratio).roundToInt().coerceAtLeast(1)
                            Bitmap.createScaledBitmap(originalBmp, targetW, targetH, true)
                        } else {
                            originalBmp
                        }

                        // Encode ke JPEG stream teroptimasi
                        val byteStream = ByteArrayOutputStream()
                        scaledBmp.compress(Bitmap.CompressFormat.JPEG, jpegQuality, byteStream)
                        val compressedBytes = byteStream.toByteArray()

                        // Hanya ganti jika ukuran stream baru lebih efisien
                        if (compressedBytes.size < xObject.stream.length || maxOriginal > maxDimension) {
                            val replacement = PDImageXObject.createFromByteArray(
                                doc,
                                compressedBytes,
                                "opt_${name.name}"
                            )
                            resources.put(name, replacement)
                            totalImagesCompressed++
                        }

                        if (scaledBmp != originalBmp) {
                            scaledBmp.recycle()
                        }
                    }
                }
            }

            // Simpan dokumen teroptimasi ke output path
            val outputFile = File(outputPath)
            outputFile.parentFile?.mkdirs()
            doc.save(outputFile)

            val resultBytes = outputFile.length()
            val savedBytes = originalBytes - resultBytes
            val reductionPercentage = if (originalBytes > 0 && savedBytes > 0) {
                ((savedBytes.toDouble() / originalBytes.toDouble()) * 100.0)
            } else {
                0.0
            }

            val isAlreadyOptimal = reductionPercentage < 5.0 && totalImagesFound == 0

            return mapOf(
                "originalPath" to inputPath,
                "outputPath" to outputPath,
                "originalBytes" to originalBytes,
                "resultBytes" to resultBytes,
                "reductionPercentage" to Math.round(reductionPercentage * 10.0) / 10.0,
                "pageCount" to pageCount,
                "hasSearchableText" to hasSearchableText,
                "alreadyOptimal" to isAlreadyOptimal,
                "message" to if (isAlreadyOptimal) {
                    "Dokumen ini sudah teroptimasi dengan sangat baik. Teks tetap dipertahankan utuh tanpa kompresi paksa."
                } else {
                    "Berhasil mengompres $totalImagesCompressed gambar dari $totalImagesFound stream gambar."
                }
            )
        } finally {
            doc.close()
        }
    }

    private fun mergePdfDocuments(
        filePaths: List<String>,
        outputPath: String
    ): Map<String, Any> {
        val merger = PDFMergerUtility()
        var expectedTotalPages = 0

        for (path in filePaths) {
            val file = File(path)
            if (file.exists()) {
                val tempDoc = PDDocument.load(file)
                expectedTotalPages += tempDoc.numberOfPages
                tempDoc.close()
                merger.addSource(file)
            }
        }

        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()
        val outputStream = FileOutputStream(outputFile)

        try {
            merger.destinationStream = outputStream
            merger.mergeDocuments(null)
        } finally {
            outputStream.close()
        }

        // Validasi integritas hasil merge
        val verifyDoc = PDDocument.load(outputFile)
        val actualPages = verifyDoc.numberOfPages
        verifyDoc.close()

        if (actualPages != expectedTotalPages) {
            throw IllegalStateException("Validasi gagal: Jumlah halaman ($actualPages) tidak sesuai total input ($expectedTotalPages).")
        }

        return mapOf(
            "outputPath" to outputPath,
            "pageCount" to actualPages,
            "resultBytes" to outputFile.length()
        )
    }

    private fun splitPdfDocument(filePath: String, outputPath: String, pages: List<Int>): Map<String, Any> {
        val sourceDoc = PDDocument.load(File(filePath))
        val targetDoc = PDDocument()
        try {
            val totalPages = sourceDoc.numberOfPages
            for (pageNum in pages) {
                if (pageNum in 1..totalPages) {
                    targetDoc.addPage(sourceDoc.getPage(pageNum - 1))
                }
            }
            val outputFile = File(outputPath)
            outputFile.parentFile?.mkdirs()
            targetDoc.save(outputFile)
            return mapOf(
                "outputPath" to outputPath,
                "pageCount" to targetDoc.numberOfPages,
                "resultBytes" to outputFile.length()
            )
        } finally {
            targetDoc.close()
            sourceDoc.close()
        }
    }
}
