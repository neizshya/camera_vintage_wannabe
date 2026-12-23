package com.neizshya.vintage_camera

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.location.Location
import android.location.LocationManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.exifinterface.media.ExifInterface
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.RgbMatrix
import androidx.media3.effect.TextureOverlay
import com.google.common.collect.ImmutableList
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.neizshya.vintagecamera/metadata"
        private const val LOCATION_REQ_CODE = 4912
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestLocationPermission" -> {
                requestLocationAccess()
                result.success(true)
            }
            "embedExifMetadata" -> {
                val args = call.arguments as? Map<*, *>
                val filePath = args?.get("filePath") as? String
                if (filePath.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "Missing filePath", null)
                    return
                }
                val ok = embedExifMetadata(filePath, args)
                result.success(ok)
            }
            "renderVintageVideo" -> {
                val args = call.arguments as? Map<*, *>
                val sourcePath = args?.get("sourcePath") as? String
                val outputPath = args?.get("outputPath") as? String
                if (sourcePath.isNullOrEmpty() || outputPath.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "Missing video paths", null)
                    return
                }
                renderVintageVideo(sourcePath, outputPath, args, result)
            }
            else -> result.notImplemented()
        }
    }

    // MARK: - Location & EXIF Metadata

    private fun requestLocationAccess() {
        val fineGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val coarseGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED

        if (!fineGranted && !coarseGranted) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION
                ),
                LOCATION_REQ_CODE
            )
        }
    }

    private fun getLastKnownLocation(): Location? {
        val fineGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val coarseGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        if (!fineGranted && !coarseGranted) return null

        val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return null
        val providers = lm.getProviders(true)
        var best: Location? = null
        for (provider in providers) {
            try {
                val loc = lm.getLastKnownLocation(provider) ?: continue
                if (best == null || loc.accuracy < best.accuracy) {
                    best = loc
                }
            } catch (_: SecurityException) {
                // Ignore provider permission errors.
            }
        }
        return best
    }

    private fun embedExifMetadata(filePath: String, args: Map<*, *>): Boolean {
        return try {
            val exif = ExifInterface(filePath)
            val cameraMake = (args["cameraMake"] as? String) ?: "Vintage"
            val cameraModel = (args["cameraModel"] as? String) ?: "Vintage Camera"
            val lensMake = (args["lensMake"] as? String) ?: cameraMake
            val lensModel = (args["lensModel"] as? String) ?: "35mm f/2.8"
            val focalLengthMm = (args["focalLengthMm"] as? Number)?.toDouble() ?: 35.0
            val apertureFNumber = (args["apertureFNumber"] as? Number)?.toDouble() ?: 2.8
            val iso = (args["iso"] as? Number)?.toInt() ?: 400
            val filmName = (args["filmName"] as? String) ?: "35mm Film"
            val capturedMillis = (args["capturedAtMillis"] as? Number)?.toLong()
                ?: System.currentTimeMillis()
            val rawSourcePath = args["rawSourcePath"] as? String

            val dateStr = SimpleDateFormat("yyyy:MM:dd HH:mm:ss", Locale.US)
                .format(Date(capturedMillis))
            val caption = "$cameraModel • $lensModel • $filmName"

            exif.setAttribute(ExifInterface.TAG_MAKE, cameraMake)
            exif.setAttribute(ExifInterface.TAG_MODEL, cameraModel)
            exif.setAttribute(ExifInterface.TAG_SOFTWARE, "Vintage Camera (VC)")
            exif.setAttribute(ExifInterface.TAG_DATETIME, dateStr)
            exif.setAttribute(ExifInterface.TAG_DATETIME_ORIGINAL, dateStr)
            exif.setAttribute(ExifInterface.TAG_DATETIME_DIGITIZED, dateStr)
            exif.setAttribute(ExifInterface.TAG_IMAGE_DESCRIPTION, caption)
            exif.setAttribute(ExifInterface.TAG_USER_COMMENT, caption)
            exif.setAttribute(ExifInterface.TAG_LENS_MAKE, lensMake)
            exif.setAttribute(ExifInterface.TAG_LENS_MODEL, lensModel)
            exif.setAttribute(
                ExifInterface.TAG_FOCAL_LENGTH,
                "${(focalLengthMm * 100.0).roundToInt()}/100"
            )
            exif.setAttribute(
                ExifInterface.TAG_FOCAL_LENGTH_IN_35MM_FILM,
                focalLengthMm.roundToInt().toString()
            )
            exif.setAttribute(
                ExifInterface.TAG_F_NUMBER,
                "${(apertureFNumber * 100.0).roundToInt()}/100"
            )
            exif.setAttribute(ExifInterface.TAG_PHOTOGRAPHIC_SENSITIVITY, iso.toString())

            if (!rawSourcePath.isNullOrEmpty() && File(rawSourcePath).exists()) {
                try {
                    val rawExif = ExifInterface(rawSourcePath)
                    val expTime = rawExif.getAttribute(ExifInterface.TAG_EXPOSURE_TIME)
                    if (!expTime.isNullOrEmpty()) {
                        exif.setAttribute(ExifInterface.TAG_EXPOSURE_TIME, expTime)
                    }
                } catch (_: Exception) {
                    // Ignore missing raw EXIF.
                }
            }

            getLastKnownLocation()?.let { loc ->
                exif.setLatLong(loc.latitude, loc.longitude)
                if (loc.hasAltitude()) {
                    exif.setAltitude(loc.altitude)
                }
            }

            exif.saveAttributes()
            true
        } catch (_: Exception) {
            false
        }
    }

    // MARK: - Native Android GPU Vintage Video Renderer (Media3 Transformer)

    @OptIn(UnstableApi::class)
    private fun renderVintageVideo(
        sourcePath: String,
        outputPath: String,
        args: Map<*, *>,
        result: MethodChannel.Result
    ) {
        try {
            val outFile = File(outputPath)
            if (outFile.exists()) outFile.delete()

            val rawList = (args["colorMatrix"] as? List<*>)
                ?.mapNotNull { (it as? Number)?.toFloat() }
            val m = if (rawList != null && rawList.size == 20) {
                rawList
            } else {
                listOf(
                    1f, 0f, 0f, 0f, 0f,
                    0f, 1f, 0f, 0f, 0f,
                    0f, 0f, 1f, 0f, 0f,
                    0f, 0f, 0f, 1f, 0f
                )
            }

            val shadowLift = (args["shadowLift"] as? Number)?.toFloat() ?: 0.08f
            val vignetteIntensity = (args["vignetteIntensity"] as? Number)?.toFloat() ?: 0.20f
            val lightLeakIntensity = (args["lightLeakIntensity"] as? Number)?.toFloat() ?: 0f
            val scanlineIntensity = (args["scanlineIntensity"] as? Number)?.toFloat() ?: 0f
            val barrelDistortion = (args["barrelDistortion"] as? Number)?.toFloat() ?: 0f
            val portraitAspectRatio = (args["portraitAspectRatio"] as? Number)?.toDouble() ?: 0.75
            val targetShortEdge = (args["targetShortEdge"] as? Number)?.toInt() ?: 1080
            val targetFps = ((args["targetFps"] as? Number)?.toInt() ?: 30).coerceIn(15, 60)
            val showDateStamp = (args["showDateStamp"] as? Boolean) ?: false
            val dateStampText = (args["dateStampText"] as? String) ?: ""
            val useSonyOsd = (args["useSonyOsd"] as? Boolean) ?: false
            val sonyOsdDateTime = (args["sonyOsdDateTime"] as? String) ?: dateStampText
            val usePanasonicOsd = (args["usePanasonicOsd"] as? Boolean) ?: false
            val panasonicTapeMode = (args["panasonicTapeMode"] as? String) ?: "SP"
            val panasonicOsdDateTime = (args["panasonicOsdDateTime"] as? String) ?: dateStampText
            val letterbox16x9Matte = (args["letterbox16x9Matte"] as? Boolean) ?: false
            val super8FilmEffects = (args["super8FilmEffects"] as? Boolean) ?: false

            // Read oriented source video dimensions.
            val retriever = MediaMetadataRetriever()
            var orientedW = 1080
            var orientedH = 1920
            try {
                retriever.setDataSource(sourcePath)
                val rawW = retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH
                )?.toIntOrNull() ?: 1080
                val rawH = retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT
                )?.toIntOrNull() ?: 1920
                val rot = retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION
                )?.toIntOrNull() ?: 0
                if (rot == 90 || rot == 270) {
                    orientedW = rawH
                    orientedH = rawW
                } else {
                    orientedW = rawW
                    orientedH = rawH
                }
            } finally {
                retriever.release()
            }

            val isPortrait = orientedH >= orientedW
            val targetRatio = if (isPortrait) portraitAspectRatio else (1.0 / portraitAspectRatio)
            fun even(v: Double): Int {
                val r = v.roundToInt()
                return max(2, r - (r % 2))
            }

            val outW: Int
            val outH: Int
            if (isPortrait) {
                val shortSide = min(targetShortEdge, orientedW).toDouble()
                outW = even(shortSide)
                outH = even(outW / targetRatio)
            } else {
                val shortSide = min(targetShortEdge, orientedH).toDouble()
                outH = even(shortSide)
                outW = even(outH * targetRatio)
            }

            val videoEffects = mutableListOf<Effect>()

            // 1. Center-crop & scale to target camcorder aspect ratio & resolution.
            videoEffects.add(
                Presentation.createForWidthAndHeight(
                    outW,
                    outH,
                    Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
                )
            )

            // 2. Vintage 4x4 OpenGL RgbMatrix (column-major) + matte shadow lift.
            val liftScale = (1f - shadowLift * 0.65f).coerceIn(0.65f, 1f)
            val liftBias = (shadowLift * 0.45f).coerceIn(0f, 0.25f)
            val glMatrix = floatArrayOf(
                m[0] * liftScale, m[5] * liftScale, m[10] * liftScale, 0f,
                m[1] * liftScale, m[6] * liftScale, m[11] * liftScale, 0f,
                m[2] * liftScale, m[7] * liftScale, m[12] * liftScale, 0f,
                (m[4] / 255f) + liftBias,
                (m[9] / 255f) + liftBias,
                (m[14] / 255f) + liftBias,
                1f
            )
            videoEffects.add(RgbMatrix { _, _ -> glMatrix })

            // 3. Target frame rate (supports 18fps Super 8 / 24 / 30 / 60).
            if (targetFps < 60) {
                videoEffects.add(FrameDropEffect.createDefaultFrameDropEffect(targetFps.toFloat()))
            }

            // 4. GPU Bitmap Overlay (vignette / MK1 fisheye hood / scanlines / light leak /
            // 16:9 letterbox / Super 8 sprocket gate / Sony & Panasonic OSD / date stamp).
            val overlayBitmap = buildVintageVideoOverlay(
                width = outW,
                height = outH,
                vignetteIntensity = vignetteIntensity,
                fisheyeHood = barrelDistortion >= 0.25f,
                lightLeakIntensity = lightLeakIntensity,
                scanlineIntensity = scanlineIntensity,
                letterbox16x9Matte = letterbox16x9Matte,
                super8FilmGate = super8FilmEffects,
                useSonyOsd = useSonyOsd,
                sonyOsdDateTime = if (showDateStamp) sonyOsdDateTime else null,
                usePanasonicOsd = usePanasonicOsd,
                panasonicTapeMode = panasonicTapeMode,
                panasonicOsdDateTime = if (showDateStamp) panasonicOsdDateTime else null,
                showDateStamp = showDateStamp,
                dateStampText = dateStampText
            )
            if (overlayBitmap != null) {
                videoEffects.add(
                    OverlayEffect(
                        ImmutableList.of<TextureOverlay>(
                            BitmapOverlay.createStaticBitmapOverlay(overlayBitmap)
                        )
                    )
                )
            }

            val mediaItem = MediaItem.fromUri(Uri.fromFile(File(sourcePath)))
            val editedMediaItem = EditedMediaItem.Builder(mediaItem)
                .setEffects(Effects(emptyList(), videoEffects))
                .build()

            var replied = false
            val transformer = Transformer.Builder(this)
                .addListener(object : Transformer.Listener {
                    override fun onCompleted(
                        composition: Composition,
                        exportResult: ExportResult
                    ) {
                        if (!replied) {
                            replied = true
                            mainHandler.post { result.success(outputPath) }
                        }
                    }

                    override fun onError(
                        composition: Composition,
                        exportResult: ExportResult,
                        exportException: ExportException
                    ) {
                        if (!replied) {
                            replied = true
                            // Graceful fallback to raw video so recording never fails.
                            mainHandler.post { result.success(sourcePath) }
                        }
                    }
                })
                .build()

            mainHandler.post {
                transformer.start(editedMediaItem, outputPath)
            }
        } catch (_: Exception) {
            result.success(sourcePath)
        }
    }

    private fun buildVintageVideoOverlay(
        width: Int,
        height: Int,
        vignetteIntensity: Float,
        fisheyeHood: Boolean,
        lightLeakIntensity: Float,
        scanlineIntensity: Float,
        letterbox16x9Matte: Boolean,
        super8FilmGate: Boolean,
        useSonyOsd: Boolean,
        sonyOsdDateTime: String?,
        usePanasonicOsd: Boolean,
        panasonicTapeMode: String,
        panasonicOsdDateTime: String?,
        showDateStamp: Boolean,
        dateStampText: String
    ): Bitmap? {
        val hasOverlay = vignetteIntensity > 0.02f ||
            fisheyeHood ||
            lightLeakIntensity > 0.02f ||
            scanlineIntensity > 0.02f ||
            letterbox16x9Matte ||
            super8FilmGate ||
            useSonyOsd ||
            usePanasonicOsd ||
            (showDateStamp && dateStampText.isNotEmpty())
        if (!hasOverlay) return null

        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val w = width.toFloat()
        val h = height.toFloat()

        // 1. MK1 Fisheye Death Lens heavy black hood OR optical radial vignette.
        if (fisheyeHood) {
            val radius = hypot(w.toDouble(), h.toDouble()).toFloat() * 0.52f
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = RadialGradient(
                    w * 0.5f,
                    h * 0.5f,
                    radius,
                    intArrayOf(
                        Color.TRANSPARENT,
                        Color.TRANSPARENT,
                        Color.argb(225, 0, 0, 0),
                        Color.BLACK
                    ),
                    floatArrayOf(0f, 0.70f, 0.87f, 1f),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawRect(0f, 0f, w, h, paint)
        } else if (vignetteIntensity > 0.02f) {
            val radius = hypot(w.toDouble(), h.toDouble()).toFloat() * 0.58f
            val edgeAlpha = (vignetteIntensity * 220f).roundToInt().coerceIn(0, 235)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = RadialGradient(
                    w * 0.5f,
                    h * 0.5f,
                    radius,
                    intArrayOf(
                        Color.TRANSPARENT,
                        Color.TRANSPARENT,
                        Color.argb(edgeAlpha, 0, 0, 0)
                    ),
                    floatArrayOf(0f, 0.48f, 1f),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawRect(0f, 0f, w, h, paint)
        }

        // 2. Warm analog light leak along right edge.
        if (lightLeakIntensity > 0.02f) {
            val leakPaint = Paint().apply {
                shader = LinearGradient(
                    0f,
                    h * 0.5f,
                    w,
                    h * 0.5f,
                    intArrayOf(
                        Color.TRANSPARENT,
                        Color.argb((lightLeakIntensity * 92f).roundToInt(), 255, 96, 31),
                        Color.argb((lightLeakIntensity * 124f).roundToInt(), 255, 168, 52)
                    ),
                    floatArrayOf(0.64f, 0.88f, 1f),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawRect(0f, 0f, w, h, leakPaint)
        }

        // 3. Interlaced VHS / Hi8 horizontal scanlines.
        if (scanlineIntensity > 0.02f) {
            val spacing = max(4f, (h / 260f).roundToInt().toFloat())
            val lineH = max(1f, spacing * 0.35f)
            val scanPaint = Paint().apply {
                color = Color.argb((scanlineIntensity * 95f).roundToInt().coerceIn(0, 72), 0, 0, 0)
            }
            var y = 0f
            while (y < h) {
                canvas.drawRect(0f, y, w, y + lineH, scanPaint)
                y += spacing
            }
        }

        // 4. Canon XL1 16:9 black letterbox bars inside 4:3.
        if (letterbox16x9Matte) {
            val barH = h * 0.125f
            val blackPaint = Paint().apply { color = Color.BLACK }
            canvas.drawRect(0f, 0f, w, barH, blackPaint)
            canvas.drawRect(0f, h - barH, w, h, blackPaint)
        }

        // 5. Kodak Super 8mm overscan rounded film gate + left rectangular sprocket hole.
        if (super8FilmGate) {
            val leftMargin = w * 0.085f
            val rightMargin = w * 0.032f
            val tbMargin = h * 0.036f
            val cornerR = w * 0.048f

            val gatePath = Path().apply {
                fillType = Path.FillType.EVEN_ODD
                addRect(0f, 0f, w, h, Path.Direction.CW)
                addRoundRect(
                    RectF(leftMargin, tbMargin, w - rightMargin, h - tbMargin),
                    cornerR,
                    cornerR,
                    Path.Direction.CW
                )
            }
            canvas.drawPath(gatePath, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.rgb(7, 6, 6)
            })

            val spW = leftMargin * 0.62f
            val spH = h * 0.145f
            val spRect = RectF(
                leftMargin * 0.44f - spW * 0.5f,
                h * 0.5f - spH * 0.5f,
                leftMargin * 0.44f + spW * 0.5f,
                h * 0.5f + spH * 0.5f
            )
            canvas.drawRoundRect(
                spRect,
                spW * 0.24f,
                spW * 0.24f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.argb(215, 255, 233, 198)
                }
            )
        }

        // 6. OSD / Retro Quartz Date Stamp.
        val margin = w * 0.045f
        val fontSize = max(22f, w * 0.033f)

        if (useSonyOsd) {
            val whitePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                textSize = fontSize
                color = Color.rgb(243, 246, 239)
                setShadowLayer(2f, 2f, 2f, Color.BLACK)
            }
            val greenPaint = Paint(whitePaint).apply {
                color = Color.rgb(110, 231, 183)
            }
            val topY = margin + fontSize
            canvas.drawText("SP ", margin, topY, whitePaint)
            canvas.drawText("Hi8", margin + whitePaint.measureText("SP "), topY, greenPaint)

            val minLabel = "90MIN"
            val minW = whitePaint.measureText(minLabel)
            canvas.drawText(minLabel, w - margin - minW, topY, whitePaint)

            if (!sonyOsdDateTime.isNullOrEmpty()) {
                val lines = sonyOsdDateTime.split("\n")
                var y = h - margin - (lines.size - 1) * (fontSize * 1.25f)
                for (line in lines) {
                    canvas.drawText(line, margin, y, whitePaint)
                    y += fontSize * 1.25f
                }
            }
        } else if (usePanasonicOsd) {
            val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                textSize = fontSize * 1.05f
                color = Color.rgb(255, 243, 176)
            }
            val strokePaint = Paint(fillPaint).apply {
                style = Paint.Style.STROKE
                strokeWidth = max(3f, fontSize * 0.16f)
                color = Color.BLACK
            }
            val modeText = "$panasonicTapeMode  VHS-C"
            val topY = margin + fontSize
            canvas.drawText(modeText, margin, topY, strokePaint)
            canvas.drawText(modeText, margin, topY, fillPaint)

            if (!panasonicOsdDateTime.isNullOrEmpty()) {
                val lines = panasonicOsdDateTime.split("\n")
                var y = h - margin - (lines.size - 1) * (fontSize * 1.25f)
                for (line in lines) {
                    canvas.drawText(line, margin, y, strokePaint)
                    canvas.drawText(line, margin, y, fillPaint)
                    y += fontSize * 1.25f
                }
            }
        } else if (showDateStamp && dateStampText.isNotEmpty()) {
            val stampPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                textSize = fontSize
                color = Color.rgb(255, 138, 46)
                setShadowLayer(fontSize * 0.25f, 0f, 0f, Color.rgb(255, 56, 0))
            }
            val tw = stampPaint.measureText(dateStampText)
            canvas.drawText(dateStampText, w - margin - tw, h - margin, stampPaint)
        }

        return bitmap
    }
}
