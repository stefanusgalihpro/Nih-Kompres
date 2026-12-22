package com.nihkompress.app

import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.graphics.BitmapFactory
import android.os.Bundle
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.cos.COSName
import com.tom_roush.pdfbox.multipdf.PDFMergerUtility
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.font.PDType1Font
import com.tom_roush.pdfbox.util.Matrix
import com.tom_roush.pdfbox.pdmodel.encryption.AccessPermission
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.pdmodel.encryption.StandardProtectionPolicy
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
    private val SHARE_CHANNEL = "com.nihkompress.app/share"
private val UPDATE_CHANNEL = "com.nihkompress.app/update"
    private var shareChannel: MethodChannel? = null
    private var pendingShare: List<Map<String, String>> = emptyList()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Inisialisasi resource loader untuk PdfBox-Android
        PDFBoxResourceLoader.init(applicationContext)
        pendingShare = readSharedFiles(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val files = readSharedFiles(intent)
        if (files.isNotEmpty()) {
            // Aplikasi sudah terbuka: kirim langsung ke Flutter.
            shareChannel?.invokeMethod("onShared", files)
        }
    }

    /** Menyalin berkas dari intent "Bagikan" ke cache agar bisa dibaca sebagai path biasa. */
    private fun readSharedFiles(intent: Intent?): List<Map<String, String>> {
        if (intent == null) return emptyList()
        val uris: List<Uri> = when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(
                if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
            )
            Intent.ACTION_SEND_MULTIPLE ->
                (if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else @Suppress("DEPRECATION") intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)) ?: emptyList()
            else -> emptyList()
        }
        if (uris.isEmpty()) return emptyList()

        val dir = File(cacheDir, "shared").apply { mkdirs() }
        val stamp = System.currentTimeMillis()
        return uris.mapIndexedNotNull { index, uri ->
            try {
                val mime = contentResolver.getType(uri) ?: ""
                val name = queryDisplayName(uri) ?: "berkas_$index"
                val safeName = name.replace(Regex("[^A-Za-z0-9._ -]"), "_")
                val target = File(dir, "${stamp}_${index}_$safeName")
                val copied = contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(target).use { output -> input.copyTo(output) }
                }
                if (copied == null) null
                else mapOf("path" to target.absolutePath, "name" to name, "mime" to mime)
            } catch (e: Exception) {
                null
            }
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) return cursor.getString(0)
        }
        return uri.lastPathSegment
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "supportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                "updatesDir" -> result.success(File(cacheDir, "updates").apply { mkdirs() }.absolutePath)
                "canInstall" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()
                )
                "openInstallPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startActivity(Intent(
                            android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        ))
                    }
                    result.success(null)
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    val updatesDir = File(cacheDir, "updates").canonicalFile
                    val apk = path?.let { File(it).canonicalFile }
                    // Hanya APK di folder cache/updates milik aplikasi sendiri.
                    if (apk == null || !apk.exists() || apk.parentFile != updatesDir || !apk.name.endsWith(".apk")) {
                        result.error("BAD_PATH", "Berkas pembaruan tidak ditemukan", null)
                    } else {
                        try {
                            val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.updates", apk)
                            startActivity(Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                            })
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("INSTALL_FAILED", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takeInitialShare") {
                    // Diambil sekali saja supaya tidak terbuka ulang saat rotasi layar.
                    result.success(pendingShare)
                    pendingShare = emptyList()
                } else {
                    result.notImplemented()
                }
            }
        }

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
                    val targetBytes = call.argument<Number>("targetBytes")?.toLong() ?: 0L

                    if (filePath == null || outputPath == null) {
                        result.error("INVALID_ARGUMENT", "Path input dan output harus valid", null)
                        return@setMethodCallHandler
                    }

                    thread {
                        try {
                            val compressionResult = compressPdfDocument(filePath, outputPath, preset, targetBytes)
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

                "stampImageOnPdf" -> {
                    val filePath = call.argument<String>("filePath")
                    val outputPath = call.argument<String>("outputPath")
                    val imagePath = call.argument<String>("imagePath")
                    val page = call.argument<Int>("page") ?: 1
                    val pageList = call.argument<List<Int>>("pages")
                    val x = call.argument<Double>("x") ?: 0.0
                    val y = call.argument<Double>("y") ?: 0.0
                    val w = call.argument<Double>("w") ?: 0.3
                    val h = call.argument<Double>("h") ?: 0.1
                    if (filePath == null || outputPath == null || imagePath == null) {
                        result.error("INVALID_ARGUMENT", "Argumen tanda tangan tidak valid", null)
                        return@setMethodCallHandler
                    }
                    thread {
                        try {
                            PDDocument.load(File(filePath)).use { doc ->
                                val image = PDImageXObject.createFromFile(imagePath, doc)
                                val targets = (pageList ?: listOf(page)).filter { it in 1..doc.numberOfPages }.distinct()
                                for (pn in targets) {
                                val pg = doc.getPage(pn - 1)
                                val box = pg.cropBox
                                PDPageContentStream(doc, pg, PDPageContentStream.AppendMode.APPEND, true, true).use { cs ->
                                    // Halaman yang diputar: koordinat tampilan dipetakan ke koordinat asli.
                                    val rot = ((pg.rotation % 360) + 360) % 360
                                    val pw = box.width; val ph = box.height
                                    val (dx, dy, dw, dh) = when (rot) {
                                        90 -> listOf(y * pw, x * ph, h * pw, w * ph)
                                        180 -> listOf((1 - x - w) * pw, y * ph, w * pw, h * ph)
                                        270 -> listOf((1 - y - h) * pw, (1 - x - w) * ph, h * pw, w * ph)
                                        else -> listOf(x * pw, (1 - y - h) * ph, w * pw, h * ph)
                                    }.map { it.toFloat() }
                                    if (rot == 0 || rot == 180) {
                                        cs.drawImage(image, box.lowerLeftX + dx, box.lowerLeftY + dy, dw, dh)
                                    } else {
                                        cs.saveGraphicsState()
                                        val m = com.tom_roush.pdfbox.util.Matrix()
                                        if (rot == 90) {
                                            m.translate(box.lowerLeftX + dx + dw, box.lowerLeftY + dy)
                                            m.rotate(Math.toRadians(90.0))
                                        } else {
                                            m.translate(box.lowerLeftX + dx, box.lowerLeftY + dy + dh)
                                            m.rotate(Math.toRadians(-90.0))
                                        }
                                        m.scale(dh, dw)
                                        cs.drawImage(image, m)
                                        cs.restoreGraphicsState()
                                    }
                                }
                                }
                                doc.save(File(outputPath))
                            }
                            runOnUiThread { result.success(true) }
                        } catch (e: InvalidPasswordException) {
                            runOnUiThread { result.error("WRONG_PASSWORD", "PDF terkunci", null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SIGN_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                "organizePdf" -> {
                    val filePath = call.argument<String>("filePath")
                    val outputPath = call.argument<String>("outputPath")
                    val order = call.argument<List<Int>>("order")
                    val turns = call.argument<List<Int>>("rotations")
                    val numbers = call.argument<Boolean>("pageNumbers") ?: false
                    if (filePath == null || outputPath == null || order == null || order.isEmpty()) {
                        result.error("INVALID_ARGUMENT", "Argumen atur halaman tidak valid", null)
                        return@setMethodCallHandler
                    }
                    thread {
                        try {
                            PDDocument.load(File(filePath)).use { src ->
                                PDDocument().use { out ->
                                    order.forEachIndexed { i, n ->
                                        if (n in 1..src.numberOfPages) {
                                            val pg = out.importPage(src.getPage(n - 1))
                                            val add = turns?.getOrNull(i) ?: 0
                                            pg.rotation = (((pg.rotation + add) % 360) + 360) % 360
                                        }
                                    }
                                    if (numbers) {
                                        val total = out.numberOfPages
                                        for (i in 0 until total) drawPageNumber(out, out.getPage(i), "${i + 1} / $total")
                                    }
                                    out.save(File(outputPath))
                                }
                            }
                            runOnUiThread { result.success(true) }
                        } catch (e: InvalidPasswordException) {
                            runOnUiThread { result.error("WRONG_PASSWORD", "PDF terkunci", null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("ORGANIZE_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                "deviceMemoryMb" -> {
                    val am = getSystemService(android.content.Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                    val info = android.app.ActivityManager.MemoryInfo()
                    am.getMemoryInfo(info)
                    result.success((info.totalMem / (1024 * 1024)).toInt())
                }

                "isPdfLocked" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath == null) {
                        result.error("INVALID_ARGUMENT", "filePath kosong", null)
                        return@setMethodCallHandler
                    }
                    thread {
                        val locked = try {
                            PDDocument.load(File(filePath)).use { false }
                        } catch (e: InvalidPasswordException) {
                            true
                        } catch (e: Exception) {
                            false
                        }
                        runOnUiThread { result.success(locked) }
                    }
                }

                "lockPdf", "unlockPdf" -> {
                    val filePath = call.argument<String>("filePath")
                    val outputPath = call.argument<String>("outputPath")
                    val password = call.argument<String>("password")
                    if (filePath == null || outputPath == null || password.isNullOrEmpty()) {
                        result.error("INVALID_ARGUMENT", "Argumen password PDF tidak valid", null)
                        return@setMethodCallHandler
                    }
                    val lock = call.method == "lockPdf"
                    thread {
                        try {
                            if (lock) {
                                PDDocument.load(File(filePath)).use { doc ->
                                    val policy = StandardProtectionPolicy(password, password, AccessPermission())
                                    policy.encryptionKeyLength = 128
                                    doc.protect(policy)
                                    doc.save(File(outputPath))
                                }
                            } else {
                                PDDocument.load(File(filePath), password).use { doc ->
                                    doc.isAllSecurityToBeRemoved = true
                                    doc.save(File(outputPath))
                                }
                            }
                            runOnUiThread { result.success(true) }
                        } catch (e: InvalidPasswordException) {
                            runOnUiThread { result.error("WRONG_PASSWORD", "Password salah", null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("PASSWORD_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                "renderPdfPages" -> {
                    val filePath = call.argument<String>("filePath")
                    val outputDir = call.argument<String>("outputDir")
                    val dpi = call.argument<Int>("dpi") ?: 150
                    val quality = call.argument<Int>("quality") ?: 85
                    val from = call.argument<Int>("from") ?: 0
                    val to = call.argument<Int>("to") ?: Int.MAX_VALUE
                    if (filePath == null || outputDir == null) {
                        result.error("INVALID_ARGUMENT", "Argumen renderPdfPages tidak valid", null)
                        return@setMethodCallHandler
                    }
                    thread {
                        try {
                            val paths = renderPdfPages(filePath, outputDir, dpi, quality, from, to)
                            runOnUiThread { result.success(paths) }
                        } catch (e: SecurityException) {
                            runOnUiThread { result.error("PDF_LOCKED", "PDF ini dikunci password.", null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("RENDER_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                "countPdfPages" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath == null) {
                        result.error("INVALID_ARGUMENT", "Argumen countPdfPages tidak valid", null)
                        return@setMethodCallHandler
                    }
                    thread {
                        try {
                            val fd = android.os.ParcelFileDescriptor.open(File(filePath), android.os.ParcelFileDescriptor.MODE_READ_ONLY)
                            val n = android.graphics.pdf.PdfRenderer(fd).use { it.pageCount }
                            runOnUiThread { result.success(n) }
                        } catch (e: SecurityException) {
                            runOnUiThread { result.error("PDF_LOCKED", "PDF ini dikunci password.", null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("RENDER_ERROR", e.localizedMessage, null) }
                        }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    /** Merender tiap halaman PDF jadi JPG berlatar putih (PdfRenderer bawaan Android). */
    private fun renderPdfPages(
        filePath: String, outputDir: String, dpi: Int, quality: Int,
        from: Int = 0, to: Int = Int.MAX_VALUE,
    ): List<String> {
        val dir = File(outputDir).apply { mkdirs() }
        val base = File(filePath).nameWithoutExtension.replace(Regex("[^A-Za-z0-9._ -]"), "_")
        val out = mutableListOf<String>()
        val fd = android.os.ParcelFileDescriptor.open(File(filePath), android.os.ParcelFileDescriptor.MODE_READ_ONLY)
        android.graphics.pdf.PdfRenderer(fd).use { renderer ->
            val start = from.coerceIn(0, renderer.pageCount)
            val end = minOf(to, renderer.pageCount)
            for (i in start until end) {
                renderer.openPage(i).use { page ->
                    var scale = dpi / 72f
                    // Batasi sisi terpanjang supaya HP kelas bawah tidak kehabisan RAM.
                    val longest = maxOf(page.width, page.height) * scale
                    if (longest > 4000f) scale *= 4000f / longest
                    val w = (page.width * scale).roundToInt().coerceAtLeast(1)
                    val h = (page.height * scale).roundToInt().coerceAtLeast(1)
                    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    bmp.eraseColor(android.graphics.Color.WHITE)
                    page.render(bmp, null, null, android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    val file = File(dir, "${base}_hal${i + 1}.jpg")
                    FileOutputStream(file).use { bmp.compress(Bitmap.CompressFormat.JPEG, quality, it) }
                    bmp.recycle()
                    out.add(file.absolutePath)
                }
            }
        }
        return out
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
        preset: String,
        targetBytes: Long
    ): Map<String, Any> {
        if (targetBytes <= 0L) {
            // Parameter optimasi berdasarkan preset:
            // small: max 1000px JPEG 60% | medium: 1400px 75% | large: 1800px 85%
            val (maxDimension, jpegQuality) = when (preset.lowercase()) {
                "small" -> Pair(1000, 60)
                "large" -> Pair(1800, 85)
                else -> Pair(1400, 75)
            }
            return compressPdfOnce(inputPath, outputPath, maxDimension, jpegQuality)
        }

        // Mode "batas ukuran": coba dari yang paling ringan ke paling kuat,
        // berhenti di tingkat pertama yang sudah di bawah target (kualitas terbaik).
        val ladder = listOf(1800 to 85, 1400 to 75, 1000 to 60, 800 to 45, 600 to 35)
        var last: Map<String, Any> = emptyMap()
        for ((maxDimension, jpegQuality) in ladder) {
            last = compressPdfOnce(inputPath, outputPath, maxDimension, jpegQuality)
            val resultBytes = (last["resultBytes"] as Number).toLong()
            val imageCount = (last["imageCount"] as Number).toInt()
            if (resultBytes <= targetBytes || imageCount == 0) break
        }
        val resultBytes = (last["resultBytes"] as Number).toLong()
        val met = resultBytes <= targetBytes
        val targetLabel = if (targetBytes >= 1024 * 1024) "${targetBytes / (1024 * 1024)} MB" else "${targetBytes / 1024} KB"
        return last + mapOf(
            "targetMet" to met,
            "message" to if (met) {
                "Berhasil: ukuran di bawah batas $targetLabel."
            } else if ((last["imageCount"] as Number).toInt() == 0) {
                "Dokumen ini hampir seluruhnya teks, jadi tidak bisa diperkecil sampai $targetLabel tanpa merusak teks."
            } else {
                "Batas $targetLabel belum tercapai walau sudah dikompres maksimal. Coba pisah PDF jadi beberapa bagian."
            }
        )
    }

    private fun compressPdfOnce(
        inputPath: String,
        outputPath: String,
        maxDimension: Int,
        jpegQuality: Int
    ): Map<String, Any> {
        val inputFile = File(inputPath)
        val originalBytes = inputFile.length()
        val doc = PDDocument.load(inputFile)

        var totalImagesFound = 0
        var totalImagesCompressed = 0
        var hasSearchableText = false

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
                "imageCount" to totalImagesFound,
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

    /** Nomor halaman di tengah bawah sesuai tampilan, juga untuk halaman yang diputar. */
    private fun drawPageNumber(doc: PDDocument, pg: PDPage, label: String) {
        val box = pg.cropBox
        val rot = ((pg.rotation % 360) + 360) % 360
        val visW = if (rot == 90 || rot == 270) box.height else box.width
        val size = 10f
        val font = PDType1Font.HELVETICA
        val tw = font.getStringWidth(label) / 1000f * size
        // Posisi dalam koordinat tampilan (kiri bawah = 0,0).
        val vx = (visW - tw) / 2f
        val vy = 18f
        val m = Matrix()
        when (rot) {
            90 -> { m.translate(box.lowerLeftX + box.width - vy, box.lowerLeftY + vx); m.rotate(Math.toRadians(90.0)) }
            180 -> { m.translate(box.lowerLeftX + box.width - vx, box.lowerLeftY + box.height - vy); m.rotate(Math.toRadians(180.0)) }
            270 -> { m.translate(box.lowerLeftX + vy, box.lowerLeftY + box.height - vx); m.rotate(Math.toRadians(270.0)) }
            else -> m.translate(box.lowerLeftX + vx, box.lowerLeftY + vy)
        }
        PDPageContentStream(doc, pg, PDPageContentStream.AppendMode.APPEND, true, true).use { cs ->
            cs.beginText()
            cs.setFont(font, size)
            cs.setNonStrokingColor(0.25f, 0.25f, 0.3f)
            cs.setTextMatrix(m)
            cs.showText(label)
            cs.endText()
        }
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
