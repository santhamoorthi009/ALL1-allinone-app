package com.example.my_first_app

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.pdf.PdfRenderer
import android.opengl.GLES20
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.os.StatFs
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import javax.microedition.khronos.egl.EGL10
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.egl.EGLContext

class MainActivity : FlutterActivity() {
    private val channelName = "all1/device_metrics"
    private val pdfChannelName = "all1/pdf_tools"
    private var cachedGpu: Map<String, String>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "getMetrics") {
                    try {
                        result.success(collectMetrics())
                    } catch (e: Exception) {
                        result.error("METRICS_ERROR", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, pdfChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "renderPagesToJpeg") {
                    val inputPath = call.argument<String>("inputPath")
                    val outputDir = call.argument<String>("outputDir")
                    val scale = call.argument<Double>("scale") ?: 1.2
                    val quality = call.argument<Int>("quality") ?: 55
                    if (inputPath == null || outputDir == null) {
                        result.error("INVALID_ARGS", "inputPath and outputDir required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val pages = renderPagesToJpeg(inputPath, outputDir, scale, quality)
                            runOnUiThread { result.success(pages) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("RENDER_ERROR", e.message, null) }
                        }
                    }.start()
                } else if (call.method == "enhanceScan") {
                    val inputPath = call.argument<String>("inputPath")
                    val outputPath = call.argument<String>("outputPath")
                    val filter = call.argument<String>("filter") ?: "magic"
                    val rotation = call.argument<Int>("rotation") ?: 0
                    val contrast = call.argument<Double>("contrast") ?: 1.2
                    val brightness = call.argument<Double>("brightness") ?: 10.0
                    if (inputPath == null || outputPath == null) {
                        result.error("INVALID_ARGS", "inputPath and outputPath required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val out = enhanceScanNative(inputPath, outputPath, filter, rotation, contrast.toFloat(), brightness.toFloat())
                            runOnUiThread { result.success(out) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SCAN_ERROR", e.message, null) }
                        }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun enhanceScanNative(
        inputPath: String,
        outputPath: String,
        filter: String,
        rotation: Int,
        contrast: Float,
        brightness: Float
    ): String {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(inputPath, opts)
        var sample = 1
        while (opts.outWidth / sample > 1600 || opts.outHeight / sample > 2200) {
            sample *= 2
        }
        val decoded = BitmapFactory.decodeFile(
            inputPath,
            BitmapFactory.Options().apply {
                inSampleSize = sample
                inPreferredConfig = Bitmap.Config.RGB_565
            }
        ) ?: throw IllegalStateException("Could not decode image")

        val rotated = if (rotation % 360 != 0) {
            val m = Matrix().apply { postRotate((rotation % 360).toFloat()) }
            Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, m, true).also {
                if (it != decoded) decoded.recycle()
            }
        } else {
            decoded
        }

        val out = Bitmap.createBitmap(rotated.width, rotated.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)

        val cm = ColorMatrix()
        when (filter) {
            "grayscale" -> {
                cm.setSaturation(0f)
                val c = contrast.coerceIn(0.6f, 2.2f)
                val t = (-0.5f * c + 0.5f) * 255f + brightness
                cm.postConcat(ColorMatrix(floatArrayOf(
                    c, 0f, 0f, 0f, t,
                    0f, c, 0f, 0f, t,
                    0f, 0f, c, 0f, t,
                    0f, 0f, 0f, 1f, 0f
                )))
            }
            "bw" -> {
                cm.setSaturation(0f)
                val c = (contrast * 2.4f).coerceIn(2.0f, 5.0f)
                val t = (-0.55f * c + 0.5f) * 255f + brightness * 2f
                cm.postConcat(ColorMatrix(floatArrayOf(
                    c, 0f, 0f, 0f, t,
                    0f, c, 0f, 0f, t,
                    0f, 0f, c, 0f, t,
                    0f, 0f, 0f, 1f, 0f
                )))
            }
            "magic" -> {
                cm.setSaturation(0.25f)
                val c = (contrast * 1.25f).coerceIn(1.0f, 2.2f)
                val t = (-0.45f * c + 0.5f) * 255f + brightness + 16f
                cm.postConcat(ColorMatrix(floatArrayOf(
                    c, 0f, 0f, 0f, t,
                    0f, c, 0f, 0f, t,
                    0f, 0f, c, 0f, t,
                    0f, 0f, 0f, 1f, 0f
                )))
            }
            else -> {
                // Original + optional mild brightness/contrast
                val t = brightness
                cm.set(floatArrayOf(
                    1f, 0f, 0f, 0f, t,
                    0f, 1f, 0f, 0f, t,
                    0f, 0f, 1f, 0f, t,
                    0f, 0f, 0f, 1f, 0f
                ))
            }
        }
        paint.colorFilter = ColorMatrixColorFilter(cm)
        canvas.drawBitmap(rotated, 0f, 0f, paint)
        rotated.recycle()

        val outFile = File(outputPath)
        FileOutputStream(outFile).use { fos ->
            out.compress(Bitmap.CompressFormat.JPEG, 88, fos)
        }
        out.recycle()
        return outFile.absolutePath
    }

    private fun renderPagesToJpeg(
        inputPath: String,
        outputDir: String,
        scale: Double,
        quality: Int
    ): List<Map<String, Any>> {
        val inFile = File(inputPath)
        val dir = File(outputDir).apply { mkdirs() }
        val pfd = ParcelFileDescriptor.open(inFile, ParcelFileDescriptor.MODE_READ_ONLY)
        val renderer = PdfRenderer(pfd)
        val results = mutableListOf<Map<String, Any>>()

        try {
            val safeScale = scale.coerceIn(0.6, 2.0)
            val safeQuality = quality.coerceIn(20, 90)

            for (i in 0 until renderer.pageCount) {
                val page = renderer.openPage(i)
                val pageW = page.width
                val pageH = page.height
                val bmpW = (pageW * safeScale).toInt().coerceIn(200, 1800)
                val bmpH = (pageH * safeScale).toInt().coerceIn(200, 2600)

                val bitmap = Bitmap.createBitmap(bmpW, bmpH, Bitmap.Config.ARGB_8888)
                Canvas(bitmap).drawColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                page.close()

                val jpgFile = File(dir, "page_$i.jpg")
                FileOutputStream(jpgFile).use { fos ->
                    bitmap.compress(Bitmap.CompressFormat.JPEG, safeQuality, fos)
                }
                bitmap.recycle()

                results.add(
                    mapOf(
                        "path" to jpgFile.absolutePath,
                        "width" to pageW.toDouble(),
                        "height" to pageH.toDouble()
                    )
                )
            }
            return results
        } finally {
            renderer.close()
            pfd.close()
        }
    }

    private fun collectMetrics(): Map<String, Any?> {
        val data = mutableMapOf<String, Any?>()

        // SoC & CPU basics
        data["hardware"] = Build.HARDWARE ?: "Unknown"
        data["board"] = Build.BOARD ?: "Unknown"
        data["abi"] = Build.SUPPORTED_ABIS.firstOrNull() ?: "Unknown"
        data["cores"] = Runtime.getRuntime().availableProcessors()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            data["socManufacturer"] = Build.SOC_MANUFACTURER ?: ""
            data["socModel"] = Build.SOC_MODEL ?: ""
        } else {
            data["socManufacturer"] = ""
            data["socModel"] = ""
        }
        data["kernel"] = System.getProperty("os.version") ?: ""
        data["securityPatch"] = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Build.VERSION.SECURITY_PATCH
        } else ""
        data["uptimeMs"] = SystemClock.elapsedRealtime()

        // CPU model from /proc/cpuinfo
        data["cpuInfoModel"] = readCpuModel()

        // Per-core clock frequencies (kHz -> MHz)
        data["coreFreqs"] = readCoreFrequencies(Runtime.getRuntime().availableProcessors())

        // Thermal zones (CPU, GPU, battery, skin °C)
        val thermals = readThermalZones()
        data["thermals"] = thermals
        val cpuTemp = thermals.firstOrNull {
            val t = (it["type"] as String).lowercase()
            t.contains("cpu") || t.contains("soc") || t.contains("tsens") || t.contains("ap")
        }?.get("tempC") as? Double
            ?: thermals.firstOrNull()?.get("tempC") as? Double
        data["cpuTempC"] = cpuTemp

        // GPU via cached offscreen EGL context
        val gpu = cachedGpu ?: queryGpuInfo().also { cachedGpu = it }
        data["gpuRenderer"] = gpu["renderer"] ?: "Unknown"
        data["gpuVendor"] = gpu["vendor"] ?: "Unknown"
        data["gpuVersion"] = gpu["version"] ?: "Unknown"

        // RAM
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mi = ActivityManager.MemoryInfo()
        am.getMemoryInfo(mi)
        data["ramTotalBytes"] = mi.totalMem
        data["ramAvailBytes"] = mi.availMem
        data["ramLowMemory"] = mi.lowMemory

        // Storage
        val stat = StatFs(Environment.getDataDirectory().path)
        data["storageTotalBytes"] = stat.totalBytes
        data["storageAvailBytes"] = stat.availableBytes

        // Battery extras
        val bIntent = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        if (bIntent != null) {
            val tempTenths = bIntent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, -1)
            data["batteryTempC"] = if (tempTenths > 0) tempTenths / 10.0 else null
            val voltageMv = bIntent.getIntExtra(BatteryManager.EXTRA_VOLTAGE, -1)
            data["batteryVoltageMv"] = if (voltageMv > 0) voltageMv else null
            data["batteryTech"] = bIntent.getStringExtra(BatteryManager.EXTRA_TECHNOLOGY) ?: ""
            data["batteryHealth"] = when (bIntent.getIntExtra(BatteryManager.EXTRA_HEALTH, -1)) {
                BatteryManager.BATTERY_HEALTH_GOOD -> "Good"
                BatteryManager.BATTERY_HEALTH_OVERHEAT -> "Overheat"
                BatteryManager.BATTERY_HEALTH_DEAD -> "Dead"
                BatteryManager.BATTERY_HEALTH_OVER_VOLTAGE -> "Over Voltage"
                BatteryManager.BATTERY_HEALTH_COLD -> "Cold"
                else -> "Unknown"
            }
            data["batteryPlugged"] = when (bIntent.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1)) {
                BatteryManager.BATTERY_PLUGGED_AC -> "AC"
                BatteryManager.BATTERY_PLUGGED_USB -> "USB"
                BatteryManager.BATTERY_PLUGGED_WIRELESS -> "Wireless"
                else -> "Battery"
            }
        }

        // Display
        val dm = resources.displayMetrics
        data["displayWidth"] = dm.widthPixels
        data["displayHeight"] = dm.heightPixels
        data["displayDpi"] = dm.densityDpi
        @Suppress("DEPRECATION")
        val refreshRate = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.refreshRate ?: 60f
        } else {
            windowManager.defaultDisplay.refreshRate
        }
        data["refreshRate"] = refreshRate.toDouble()

        return data
    }

    private fun readCpuModel(): String {
        return try {
            val file = File("/proc/cpuinfo")
            if (!file.canRead()) return ""
            val lines = file.readLines()
            for (key in listOf("Hardware", "model name", "Processor")) {
                val match = lines.firstOrNull { it.startsWith(key, ignoreCase = true) && it.contains(":") }
                if (match != null) {
                    val value = match.substringAfter(":").trim()
                    if (value.isNotEmpty()) return value
                }
            }
            ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun readCoreFrequencies(coreCount: Int): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        for (i in 0 until coreCount) {
            val cur = readLongFile("/sys/devices/system/cpu/cpu$i/cpufreq/scaling_cur_freq")
            val max = readLongFile("/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_max_freq")
            val min = readLongFile("/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_min_freq")
            list.add(
                mapOf(
                    "core" to i,
                    "curMhz" to if (cur > 0) (cur / 1000.0) else 0.0,
                    "maxMhz" to if (max > 0) (max / 1000.0) else 0.0,
                    "minMhz" to if (min > 0) (min / 1000.0) else 0.0
                )
            )
        }
        return list
    }

    private fun readLongFile(path: String): Long {
        return try {
            val f = File(path)
            if (f.canRead()) f.readText().trim().toLongOrNull() ?: 0L else 0L
        } catch (_: Exception) {
            0L
        }
    }

    private fun readThermalZones(): List<Map<String, Any>> {
        val zones = mutableListOf<Map<String, Any>>()
        try {
            val thermalDir = File("/sys/class/thermal")
            if (!thermalDir.exists() || !thermalDir.canRead()) return zones
            val entries = thermalDir.listFiles { f -> f.name.startsWith("thermal_zone") } ?: return zones
            for (z in entries.sortedBy { it.name }) {
                val typeFile = File(z, "type")
                val tempFile = File(z, "temp")
                if (!tempFile.canRead()) continue
                val raw = tempFile.readText().trim().toDoubleOrNull() ?: continue
                val tempC = when {
                    raw > 1000.0 -> raw / 1000.0
                    raw > 150.0 -> raw / 10.0
                    else -> raw
                }
                if (tempC < -20.0 || tempC > 130.0) continue
                val typeName = if (typeFile.canRead()) typeFile.readText().trim() else z.name
                zones.add(mapOf("type" to typeName, "tempC" to tempC))
            }
        } catch (_: Exception) {
        }
        return zones.take(12)
    }

    private fun queryGpuInfo(): Map<String, String> {
        return try {
            val egl = EGLContext.getEGL() as EGL10
            val display = egl.eglGetDisplay(EGL10.EGL_DEFAULT_DISPLAY)
            val version = IntArray(2)
            egl.eglInitialize(display, version)

            val configAttribs = intArrayOf(
                EGL10.EGL_RENDERABLE_TYPE, 4, // EGL_OPENGL_ES2_BIT
                EGL10.EGL_SURFACE_TYPE, EGL10.EGL_PBUFFER_BIT,
                EGL10.EGL_RED_SIZE, 8,
                EGL10.EGL_GREEN_SIZE, 8,
                EGL10.EGL_BLUE_SIZE, 8,
                EGL10.EGL_NONE
            )
            val configs = arrayOfNulls<EGLConfig>(1)
            val numConfigs = IntArray(1)
            egl.eglChooseConfig(display, configAttribs, configs, 1, numConfigs)
            val config = configs[0] ?: return mapOf()

            val contextAttribs = intArrayOf(0x3098, 2, EGL10.EGL_NONE) // EGL_CONTEXT_CLIENT_VERSION
            val context = egl.eglCreateContext(display, config, EGL10.EGL_NO_CONTEXT, contextAttribs)
            val surface = egl.eglCreatePbufferSurface(
                display,
                config,
                intArrayOf(EGL10.EGL_WIDTH, 1, EGL10.EGL_HEIGHT, 1, EGL10.EGL_NONE)
            )
            egl.eglMakeCurrent(display, surface, surface, context)

            val info = mapOf(
                "renderer" to (GLES20.glGetString(GLES20.GL_RENDERER) ?: "Unknown"),
                "vendor" to (GLES20.glGetString(GLES20.GL_VENDOR) ?: "Unknown"),
                "version" to (GLES20.glGetString(GLES20.GL_VERSION) ?: "Unknown")
            )

            egl.eglMakeCurrent(display, EGL10.EGL_NO_SURFACE, EGL10.EGL_NO_SURFACE, EGL10.EGL_NO_CONTEXT)
            egl.eglDestroySurface(display, surface)
            egl.eglDestroyContext(display, context)
            egl.eglTerminate(display)
            info
        } catch (_: Exception) {
            mapOf()
        }
    }
}
