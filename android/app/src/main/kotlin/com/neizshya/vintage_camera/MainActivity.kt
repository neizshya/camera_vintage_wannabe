package com.neizshya.vintage_camera

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import java.lang.ref.WeakReference
import java.util.concurrent.TimeUnit
import kotlin.math.pow
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.location.Location
import android.location.LocationManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.OrientationEventListener
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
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
import androidx.media3.effect.ScaleAndRotateTransformation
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
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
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
        private const val ORIENTATION_CHANNEL = "com.neizshya.vintagecamera/orientation"
        private const val LOCATION_REQ_CODE = 4912
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var orientationEventListener: OrientationEventListener? = null
    private var orientationSink: EventChannel.EventSink? = null
    @Volatile private var lastPhysicalOrientation = "portraitUp"
    private var activeManualCameraId: String? = null
    private var manualAfActive = false
    private var manualFocusDiopters = 0.0f
    private var manualAeActive = false
    private var manualIso = 100
    private var manualExposureNs = 8_000_000L

    private fun clearManualStateIfCameraChanged(cameraId: String) {
        if (activeManualCameraId != null && activeManualCameraId != cameraId) {
            manualAfActive = false
            manualFocusDiopters = 0.0f
            manualAeActive = false
        }
        activeManualCameraId = cameraId
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ORIENTATION_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    orientationSink = events
                    events?.success(lastPhysicalOrientation)
                    ensureOrientationListenerStarted()
                }

                override fun onCancel(arguments: Any?) {
                    orientationSink = null
                }
            })
        ensureOrientationListenerStarted()
    }

    private fun ensureOrientationListenerStarted() {
        if (orientationEventListener != null) return
        val listener = object : OrientationEventListener(this) {
            override fun onOrientationChanged(orientation: Int) {
                if (orientation == ORIENTATION_UNKNOWN) return
                val next = when {
                    orientation in 45..134 -> "landscapeRight"
                    orientation in 135..224 -> "portraitDown"
                    orientation in 225..314 -> "landscapeLeft"
                    else -> "portraitUp"
                }
                if (next != lastPhysicalOrientation) {
                    lastPhysicalOrientation = next
                    mainHandler.post { orientationSink?.success(next) }
                }
            }
        }
        if (listener.canDetectOrientation()) {
            listener.enable()
            orientationEventListener = listener
        }
    }

    override fun onDestroy() {
        orientationEventListener?.disable()
        orientationEventListener = null
        orientationSink = null
        super.onDestroy()
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getDeviceOrientation" -> {
                result.success(lastPhysicalOrientation)
            }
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
            "saveMediaToGallery" -> {
                val args = call.arguments as? Map<*, *>
                val filePath = args?.get("filePath") as? String
                val isVideo = (args?.get("isVideo") as? Boolean) ?: false
                if (filePath.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "Missing filePath", null)
                    return
                }
                Thread {
                    try {
                        saveMediaToAndroidGallery(filePath, isVideo)
                        mainHandler.post { result.success(true) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("SAVE_FAILED", e.localizedMessage ?: e.toString(), null)
                        }
                    }
                }.start()
            }
            "decodePhotoToRgba" -> {
                val args = call.arguments as? Map<*, *>
                val sourcePath = args?.get("sourcePath") as? String
                val outputRawPath = args?.get("outputRawPath") as? String
                val maxLongEdge = (args?.get("maxLongEdge") as? Number)?.toInt() ?: 2048
                val apertureFNumber = (args?.get("apertureFNumber") as? Number)?.toDouble() ?: 2.8
                val focalLengthMm = (args?.get("focalLengthMm") as? Number)?.toDouble() ?: 35.0
                val bokehStyle = (args?.get("bokehStyle") as? String) ?: "smooth"
                val disableApertureBokeh = (args?.get("disableApertureBokeh") as? Boolean) ?: false
                val applyPhysicalOrientation = (args?.get("applyPhysicalOrientation") as? Boolean) ?: false
                val captureOrientation = args?.get("captureOrientation") as? String
                if (sourcePath.isNullOrEmpty() || outputRawPath.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "Missing decode paths", null)
                    return
                }
                Thread {
                    try {
                        val dims = decodePhotoToRgba(
                            sourcePath,
                            outputRawPath,
                            maxLongEdge,
                            apertureFNumber,
                            focalLengthMm,
                            bokehStyle,
                            disableApertureBokeh,
                            applyPhysicalOrientation,
                            captureOrientation
                        )
                        mainHandler.post { result.success(dims) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("DECODE_FAILED", e.localizedMessage ?: e.toString(), null)
                        }
                    }
                }.start()
            }
            "encodeRgbaToJpeg" -> {
                val args = call.arguments as? Map<*, *>
                val rawPath = args?.get("rawPath") as? String
                val outputPath = args?.get("outputPath") as? String
                val width = (args?.get("width") as? Number)?.toInt() ?: 0
                val height = (args?.get("height") as? Number)?.toInt() ?: 0
                val quality = (((args?.get("quality") as? Number)?.toDouble() ?: 0.92) * 100.0)
                    .roundToInt()
                    .coerceIn(50, 100)
                if (rawPath.isNullOrEmpty() || outputPath.isNullOrEmpty() || width <= 0 || height <= 0) {
                    result.error("INVALID_ARGS", "Missing encode args", null)
                    return
                }
                Thread {
                    try {
                        encodeRgbaToJpeg(rawPath, width, height, outputPath, quality)
                        mainHandler.post { result.success(true) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("ENCODE_FAILED", e.localizedMessage ?: e.toString(), null)
                        }
                    }
                }.start()
            }
            "getManualCapabilities" -> {
                val args = call.arguments as? Map<*, *>
                val cameraId = (args?.get("cameraId") as? String) ?: ""
                result.success(getManualCapabilities(cameraId))
            }
            "setManualFocus" -> {
                val args = call.arguments as? Map<*, *>
                val cameraId = (args?.get("cameraId") as? String) ?: ""
                val position = (args?.get("position") as? Number)?.toDouble() ?: 0.5
                result.success(setManualFocus(cameraId, position))
            }
            "resetAutoFocus" -> {
                val args = call.arguments as? Map<*, *>
                val cameraId = (args?.get("cameraId") as? String) ?: ""
                result.success(resetAutoFocus(cameraId))
            }
            "setManualExposure" -> {
                val args = call.arguments as? Map<*, *>
                val cameraId = (args?.get("cameraId") as? String) ?: ""
                val iso = (args?.get("iso") as? Number)?.toDouble() ?: 100.0
                val durationSec = (args?.get("durationSec") as? Number)?.toDouble() ?: (1.0 / 125.0)
                result.success(setManualExposure(cameraId, iso, durationSec))
            }
            "resetAutoExposure" -> {
                val args = call.arguments as? Map<*, *>
                val cameraId = (args?.get("cameraId") as? String) ?: ""
                result.success(resetAutoExposure(cameraId))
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
            val exposureBias = (args["exposureBias"] as? Number)?.toDouble() ?: 0.0
            val manualShutterSec = (args["manualShutterSec"] as? Number)?.toDouble()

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

            exif.setAttribute(
                ExifInterface.TAG_EXPOSURE_BIAS_VALUE,
                "${(exposureBias * 100.0).roundToInt()}/100"
            )
            if (manualShutterSec != null && manualShutterSec > 0.0) {
                exif.setAttribute(
                    ExifInterface.TAG_EXPOSURE_TIME,
                    manualShutterSec.toString()
                )
            } else if (!rawSourcePath.isNullOrEmpty() && File(rawSourcePath).exists()) {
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

    // MARK: - Pro Mode Native Manual Focus (MF) & Exposure (ISO / Shutter Speed) via CameraX Camera2 Interop

    @OptIn(ExperimentalCamera2Interop::class)
    private fun findActiveCameraXCamera(targetCameraId: String): Camera? {
        return try {
            val engine = flutterEngine ?: return null
            val pluginClass = Class.forName("io.flutter.plugins.camerax.CameraAndroidCameraxPlugin")
            @Suppress("UNCHECKED_CAST")
            val plugin = engine.plugins.get(
                pluginClass as Class<out io.flutter.embedding.engine.plugins.FlutterPlugin>
            ) ?: run {
                Log.w("VintageCamera", "CameraAndroidCameraxPlugin not registered on engine")
                return null
            }

            val registrarField = pluginClass.getDeclaredField("proxyApiRegistrar")
            registrarField.isAccessible = true
            val registrar = registrarField.get(plugin) ?: return null

            val getImMethod = registrar.javaClass.getMethod("getInstanceManager")
            val instanceManager = getImMethod.invoke(registrar) ?: return null

            var matched: Camera? = null
            var matchedId = Long.MIN_VALUE
            var latest: Camera? = null
            var latestId = Long.MIN_VALUE

            fun inspectEntry(id: Long, rawObj: Any?) {
                val obj = if (rawObj is WeakReference<*>) rawObj.get() else rawObj
                if (obj is Camera) {
                    if (id > latestId) {
                        latestId = id
                        latest = obj
                    }
                    if (targetCameraId.isNotEmpty()) {
                        try {
                            val cam2Info = Camera2CameraInfo.from(obj.cameraInfo)
                            if (cam2Info.cameraId == targetCameraId && id > matchedId) {
                                matchedId = id
                                matched = obj
                            }
                        } catch (_: Exception) {
                            // Ignore non-Camera2 CameraInfo instances.
                        }
                    }
                }
            }

            for (fieldName in listOf("strongInstances", "weakInstances")) {
                try {
                    val mapField = instanceManager.javaClass.getDeclaredField(fieldName)
                    mapField.isAccessible = true
                    val map = mapField.get(instanceManager) as? Map<*, *> ?: continue
                    for ((k, v) in map) {
                        val id = (k as? Long) ?: Long.MIN_VALUE
                        inspectEntry(id, v)
                    }
                } catch (_: Exception) {
                    // Continue scanning remaining instance map.
                }
            }
            val found = matched ?: latest
            if (found == null) {
                Log.w("VintageCamera", "No active CameraX Camera found for id=$targetCameraId")
            }
            found
        } catch (e: Exception) {
            Log.w("VintageCamera", "findActiveCameraXCamera failed: ${e.message}", e)
            null
        }
    }

    private fun getCameraCharacteristics(cameraId: String): Pair<String, CameraCharacteristics>? {
        return try {
            val cm = getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return null
            val resolvedId = if (cameraId.isNotEmpty() && cm.cameraIdList.contains(cameraId)) {
                cameraId
            } else {
                cm.cameraIdList.firstOrNull { id ->
                    val chars = cm.getCameraCharacteristics(id)
                    chars.get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_BACK
                } ?: cm.cameraIdList.firstOrNull() ?: return null
            }
            Pair(resolvedId, cm.getCameraCharacteristics(resolvedId))
        } catch (_: Exception) {
            null
        }
    }

    private fun getManualCapabilities(cameraId: String): Map<String, Any> {
        val pair = getCameraCharacteristics(cameraId)
            ?: return mapOf(
                "supportsManualFocus" to false,
                "supportsManualExposure" to false
            )
        val chars = pair.second
        val capabilities = chars.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES) ?: IntArray(0)
        val hasManualSensor = capabilities.contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR)

        val minFocusDist = chars.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f
        val supportsMf = minFocusDist > 0f

        val isoRange = chars.get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)
        val expRange = chars.get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)
        val supportsAe = hasManualSensor && isoRange != null && expRange != null

        val minIso = (isoRange?.lower ?: 100).toDouble()
        val maxIso = (isoRange?.upper ?: 3200).toDouble()
        val minDurSec = ((expRange?.lower ?: 100_000L).toDouble() / 1_000_000_000.0).coerceAtLeast(1.0 / 8000.0)
        val maxDurSec = ((expRange?.upper ?: 1_000_000_000L).toDouble() / 1_000_000_000.0)
            .coerceIn(minDurSec, 1.0)

        return mapOf(
            "supportsManualFocus" to supportsMf,
            "supportsManualExposure" to supportsAe,
            "minIso" to minIso,
            "maxIso" to maxIso,
            "minExposureDurationSec" to minDurSec,
            "maxExposureDurationSec" to maxDurSec,
            "currentIso" to if (manualAeActive) manualIso.toDouble() else (200.0.coerceIn(minIso, maxIso)),
            "currentExposureDurationSec" to if (manualAeActive) {
                (manualExposureNs.toDouble() / 1_000_000_000.0).coerceIn(minDurSec, maxDurSec)
            } else {
                (1.0 / 125.0).coerceIn(minDurSec, maxDurSec)
            },
            "currentLensPosition" to if (manualAfActive && minFocusDist > 0f) {
                (1.0f - (manualFocusDiopters / minFocusDist)).coerceIn(0f, 1f).toDouble()
            } else {
                0.5
            }
        )
    }

    @OptIn(ExperimentalCamera2Interop::class)
    private fun applyCombinedManualOptions(
        cameraId: String,
        cancelOngoingAf: Boolean = false
    ): Boolean {
        val camera = findActiveCameraXCamera(cameraId) ?: return false
        return try {
            // Cancel ongoing CameraX focus/metering before locking manual focus distance
            // so OEM HALs do not override CONTROL_AF_MODE_OFF.
            if (cancelOngoingAf) {
                try {
                    camera.cameraControl.cancelFocusAndMetering()
                } catch (_: Exception) {
                    // Safe to proceed even if no metering action is active.
                }
            }

            val c2Control = Camera2CameraControl.from(camera.cameraControl)
            val builder = CaptureRequestOptions.Builder()

            if (manualAfActive) {
                builder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_AF_MODE,
                    CaptureRequest.CONTROL_AF_MODE_OFF
                )
                builder.setCaptureRequestOption(
                    CaptureRequest.LENS_FOCUS_DISTANCE,
                    manualFocusDiopters
                )
            } else {
                builder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_AF_MODE,
                    CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE
                )
            }

            if (manualAeActive) {
                // CONTROL_MODE_AUTO + AE_LOCK=false + SENSOR_FRAME_DURATION are required by
                // Samsung, Xiaomi, Oppo, and Pixel Camera2 HALs for reliable manual ISO/SS.
                builder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_MODE,
                    CaptureRequest.CONTROL_MODE_AUTO
                )
                builder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_AE_MODE,
                    CaptureRequest.CONTROL_AE_MODE_OFF
                )
                builder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_AE_LOCK,
                    false
                )
                builder.setCaptureRequestOption(
                    CaptureRequest.SENSOR_SENSITIVITY,
                    manualIso
                )
                builder.setCaptureRequestOption(
                    CaptureRequest.SENSOR_EXPOSURE_TIME,
                    manualExposureNs
                )
                builder.setCaptureRequestOption(
                    CaptureRequest.SENSOR_FRAME_DURATION,
                    max(manualExposureNs, 33_333_333L)
                )
            } else {
                builder.setCaptureRequestOption(
                    CaptureRequest.CONTROL_AE_MODE,
                    CaptureRequest.CONTROL_AE_MODE_ON
                )
            }

            // Use addCaptureRequestOptions instead of set/clear so plugin options
            // (such as CONTROL_AE_LOCK) are preserved instead of wiped.
            c2Control.addCaptureRequestOptions(builder.build())
            true
        } catch (e: Exception) {
            Log.w("VintageCamera", "applyCombinedManualOptions failed: ${e.message}", e)
            false
        }
    }

    private fun setManualFocus(cameraId: String, position: Double): Boolean {
        val pair = getCameraCharacteristics(cameraId) ?: return false
        clearManualStateIfCameraChanged(pair.first)
        val minFocusDist = pair.second.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f
        if (minFocusDist <= 0f) return false

        val wasActive = manualAfActive
        val clampedPos = position.coerceIn(0.0, 1.0).toFloat()
        // Android diopters: 0.0f = infinity, minFocusDist = closest macro (inverted vs iOS).
        manualAfActive = true
        manualFocusDiopters = (1.0f - clampedPos) * minFocusDist
        return applyCombinedManualOptions(pair.first, cancelOngoingAf = !wasActive)
    }

    private fun resetAutoFocus(cameraId: String): Boolean {
        clearManualStateIfCameraChanged(cameraId)
        manualAfActive = false
        manualFocusDiopters = 0.0f
        return applyCombinedManualOptions(cameraId, cancelOngoingAf = true)
    }

    private fun setManualExposure(cameraId: String, iso: Double, durationSec: Double): Boolean {
        val pair = getCameraCharacteristics(cameraId) ?: return false
        clearManualStateIfCameraChanged(pair.first)
        val chars = pair.second
        val isoRange = chars.get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE) ?: return false
        val expRange = chars.get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE) ?: return false

        val clampedIso = iso.roundToInt().coerceIn(isoRange.lower, isoRange.upper)
        val rawNs = (durationSec * 1_000_000_000.0).toLong()
        val maxNs = min(expRange.upper, 1_000_000_000L)
        val clampedNs = rawNs.coerceIn(expRange.lower, maxNs)

        manualAeActive = true
        manualIso = clampedIso
        manualExposureNs = clampedNs
        return applyCombinedManualOptions(pair.first)
    }

    private fun resetAutoExposure(cameraId: String): Boolean {
        clearManualStateIfCameraChanged(cameraId)
        manualAeActive = false
        return applyCombinedManualOptions(cameraId)
    }

    // MARK: - Fast Native Hardware JPEG Decode / Encode (RGBA8888)

    private fun decodePhotoToRgba(
        sourcePath: String,
        outputRawPath: String,
        maxLongEdge: Int,
        apertureFNumber: Double = 2.8,
        focalLengthMm: Double = 35.0,
        bokehStyle: String = "smooth",
        disableApertureBokeh: Boolean = false,
        applyPhysicalOrientation: Boolean = false,
        captureOrientation: String? = null
    ): Map<String, Int> {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(sourcePath, bounds)
        val origLong = max(bounds.outWidth, bounds.outHeight)
        if (origLong <= 0) {
            throw IllegalStateException("Unable to read JPEG dimensions")
        }

        var sampleSize = 1
        while (origLong / (sampleSize * 2) >= maxLongEdge) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        var bitmap = BitmapFactory.decodeFile(sourcePath, decodeOpts)
            ?: throw IllegalStateException("BitmapFactory failed to decode $sourcePath")

        val matrix = Matrix()
        var needsTransform = false
        try {
            val exif = ExifInterface(sourcePath)
            when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> {
                    matrix.postRotate(90f)
                    needsTransform = true
                }
                ExifInterface.ORIENTATION_ROTATE_180 -> {
                    matrix.postRotate(180f)
                    needsTransform = true
                }
                ExifInterface.ORIENTATION_ROTATE_270 -> {
                    matrix.postRotate(270f)
                    needsTransform = true
                }
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> {
                    matrix.postScale(-1f, 1f)
                    needsTransform = true
                }
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> {
                    matrix.postScale(1f, -1f)
                    needsTransform = true
                }
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.postRotate(90f)
                    matrix.postScale(-1f, 1f)
                    needsTransform = true
                }
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.postRotate(270f)
                    matrix.postScale(-1f, 1f)
                    needsTransform = true
                }
            }
        } catch (_: Exception) {
            // Proceed without orientation transform if EXIF cannot be read.
        }

        // When preview capture is locked at portraitUp (so only UI chrome rotates),
        // rotate saved photos upright using the physical orientation sensor reading.
        if (applyPhysicalOrientation) {
            val effectiveOrientation = if (!captureOrientation.isNullOrEmpty()) {
                captureOrientation
            } else {
                lastPhysicalOrientation
            }
            val physicalDeg = when (effectiveOrientation) {
                "landscapeLeft" -> 270f
                "landscapeRight" -> 90f
                "portraitDown" -> 180f
                else -> 0f
            }
            if (physicalDeg != 0f) {
                matrix.postRotate(physicalDeg)
                needsTransform = true
            }
        }

        val currentLong = max(bitmap.width, bitmap.height)
        if (currentLong > maxLongEdge) {
            val scale = maxLongEdge.toFloat() / currentLong.toFloat()
            matrix.postScale(scale, scale)
            needsTransform = true
        }

        if (needsTransform || bitmap.config != Bitmap.Config.ARGB_8888) {
            val transformed = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            if (transformed !== bitmap) {
                bitmap.recycle()
                bitmap = transformed
            }
            if (bitmap.config != Bitmap.Config.ARGB_8888) {
                val argb = bitmap.copy(Bitmap.Config.ARGB_8888, false)
                bitmap.recycle()
                bitmap = argb
            }
        }

        val width = bitmap.width
        val height = bitmap.height
        val buffer = ByteBuffer.allocate(width * height * 4)
        bitmap.copyPixelsToBuffer(buffer)
        val rgba = buffer.array()
        if (!disableApertureBokeh) {
            applyApertureBokehIfNeeded(bitmap, rgba, width, height, apertureFNumber, focalLengthMm, bokehStyle)
        }
        bitmap.recycle()

        File(outputRawPath).writeBytes(rgba)
        return mapOf("width" to width, "height" to height)
    }

    /// Aperture + Focal Length Depth-of-Field / Bokeh simulation matching iOS:
    /// Uses Google ML Kit Subject Segmentation on a 512px proxy so people & objects
    /// stay sharp while backgrounds blur proportionally to entrance pupil (f / N)
    /// normalized to 50mm f/1.4. Holga (f/8), QuickSnap (f/10), and Polaroid (f/11) keep deep focus.
    private fun applyApertureBokehIfNeeded(
        fullBitmap: Bitmap,
        fullRgba: ByteArray,
        width: Int,
        height: Int,
        apertureFNumber: Double,
        focalLengthMm: Double,
        bokehStyle: String
    ) {
        if (apertureFNumber >= 7.5) return
        val entrancePupilMm = max(1.0, focalLengthMm) / max(1.0, apertureFNumber)
        val refPupilMm = 50.0 / 1.4
        val bokehStrength = (entrancePupilMm / refPupilMm).pow(0.85).coerceIn(0.0, 1.35)
        if (bokehStrength < 0.08) return

        val proxyMax = 512
        val scale = min(1f, proxyMax.toFloat() / max(width, height).toFloat())
        val pw = max(32, (width * scale).roundToInt())
        val ph = max(32, (height * scale).roundToInt())
        val proxyBitmap = Bitmap.createScaledBitmap(fullBitmap, pw, ph, true)

        val maskFloats = try {
            val options = SubjectSegmenterOptions.Builder()
                .enableForegroundConfidenceMask()
                .build()
            val segmenter = SubjectSegmentation.getClient(options)
            try {
                val inputImage = InputImage.fromBitmap(proxyBitmap, 0)
                val result = Tasks.await(segmenter.process(inputImage), 2500L, TimeUnit.MILLISECONDS)
                val conf = result.foregroundConfidenceMask ?: return
                conf.rewind()
                val arr = FloatArray(pw * ph)
                conf.get(arr)
                arr
            } finally {
                segmenter.close()
            }
        } catch (e: Exception) {
            Log.w("VintageCamera", "Subject bokeh skipped: ${e.message}")
            return
        } finally {
            if (proxyBitmap !== fullBitmap) proxyBitmap.recycle()
        }

        // Filter out detached tiny props & distant secondary background people by keeping only
        // dominant foreground connected components (matching iOS Vision dominant-instance filter).
        filterDominantSubjectComponents(maskFloats, pw, ph)

        // Skip bokeh on flat scenes/landscapes with no clear foreground subject.
        var fgPixels = 0
        for (v in maskFloats) {
            if (v > 0.5f) fgPixels++
        }
        val fgRatio = fgPixels.toFloat() / (pw * ph).toFloat()
        if (fgRatio < 0.03f || fgRatio > 0.94f) return

        // Downscale to 0.5x (capped at 1440px long edge) for 4x sharper detail than 0.25x.
        val blurScale = min(0.5f, 1440f / max(1, max(width, height)).toFloat())
        val bw = max(96, (width * blurScale).roundToInt())
        val bh = max(96, (height * blurScale).roundToInt())
        val smallBitmap = Bitmap.createScaledBitmap(fullBitmap, bw, bh, true)
        val smallPixels = IntArray(bw * bh)
        smallBitmap.getPixels(smallPixels, 0, bw, 0, 0, bw, bh)
        smallBitmap.recycle()

        // Sample eroded background weights on small grid so foreground colors NEVER bleed as halos.
        val bgWeights = FloatArray(bw * bh)
        val bxScale = (pw - 1).toFloat() / max(1, bw - 1).toFloat()
        val byScale = (ph - 1).toFloat() / max(1, bh - 1).toFloat()
        for (y in 0 until bh) {
            val fy = (y * byScale).coerceIn(0f, (ph - 1).toFloat())
            val y0 = fy.toInt()
            val y1 = min(ph - 1, y0 + 1)
            val ty = fy - y0
            val mRow0 = y0 * pw
            val mRow1 = y1 * pw
            val outRow = y * bw
            for (x in 0 until bw) {
                val fx = (x * bxScale).coerceIn(0f, (pw - 1).toFloat())
                val x0 = fx.toInt()
                val x1 = min(pw - 1, x0 + 1)
                val tx = fx - x0
                val top = maskFloats[mRow0 + x0] + (maskFloats[mRow0 + x1] - maskFloats[mRow0 + x0]) * tx
                val bot = maskFloats[mRow1 + x0] + (maskFloats[mRow1 + x1] - maskFloats[mRow1 + x0]) * tx
                val fg = (top + (bot - top) * ty).coerceIn(0f, 1f)
                bgWeights[outRow + x] = ((1f - fg - 0.16f) / 0.84f).coerceIn(0f, 1f)
            }
        }

        val scaleRef = max(1.0, min(width, height).toDouble() / 1920.0)
        // Calibrated optical scale (14.0 instead of 22.0) prevents nuclear sticker-cutout mush
        // while keeping f/1.4–f/2.0 creamy and f/2.8–f/5.6 naturally restrained.
        val farRadius = (bokehStrength * 14.0 * scaleRef * blurScale).roundToInt().coerceIn(1, 20)
        val nearRadius = max(1, (farRadius * 0.42f).roundToInt())
        val passes = if (bokehStyle == "heptagonal") 2 else 3
        val boostHighlights = bokehStyle == "heptagonal" || bokehStyle == "zeiss_disc"

        val farPixels = smallPixels.copyOf()
        val nearPixels = smallPixels
        blurBackgroundNormalizedInPlace(farPixels, bgWeights, bw, bh, farRadius, passes, boostHighlights)
        blurBackgroundNormalizedInPlace(nearPixels, bgWeights, bw, bh, nearRadius, passes, false)

        // Build a smooth progressive depth-falloff mask from the subject silhouette on the small
        // grid: pixels close to the subject get gentle `nearPixels`, far background gets `farPixels`.
        val falloff = FloatArray(bw * bh)
        for (i in 0 until bw * bh) {
            falloff[i] = (1f - bgWeights[i]).coerceIn(0f, 1f)
        }
        val falloffRadius = max(6, (min(bw, bh) * 0.08f).roundToInt())
        blurFloatFieldInPlace(falloff, bw, bh, falloffRadius, passes = 2)

        for (i in 0 until bw * bh) {
            // Smoothstep so near-subject halo stays soft and far background reaches full bokeh.
            val tNear = (falloff[i] * 1.15f).coerceIn(0f, 1f)
            val nearW = tNear * tNear * (3f - 2f * tNear)
            val farW = 1f - nearW
            val nf = nearPixels[i]
            val ff = farPixels[i]
            val r = (((nf shr 16) and 0xFF) * nearW + ((ff shr 16) and 0xFF) * farW).roundToInt().coerceIn(0, 255)
            val g = (((nf shr 8) and 0xFF) * nearW + ((ff shr 8) and 0xFF) * farW).roundToInt().coerceIn(0, 255)
            val b = ((nf and 0xFF) * nearW + (ff and 0xFF) * farW).roundToInt().coerceIn(0, 255)
            nearPixels[i] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
        }

        val blurredBitmap = Bitmap.createBitmap(nearPixels, bw, bh, Bitmap.Config.ARGB_8888)
        val upscaledBg = Bitmap.createScaledBitmap(blurredBitmap, width, height, true)
        blurredBitmap.recycle()

        val bgBuf = ByteBuffer.allocate(width * height * 4)
        upscaledBg.copyPixelsToBuffer(bgBuf)
        upscaledBg.recycle()
        val bgRgba = bgBuf.array()

        // Bilinearly sample mask and composite sharp foreground over clean progressive background.
        val xScale = (pw - 1).toFloat() / max(1, width - 1).toFloat()
        val yScale = (ph - 1).toFloat() / max(1, height - 1).toFloat()
        for (y in 0 until height) {
            val fy = (y * yScale).coerceIn(0f, (ph - 1).toFloat())
            val y0 = fy.toInt()
            val y1 = min(ph - 1, y0 + 1)
            val ty = fy - y0
            val mRow0 = y0 * pw
            val mRow1 = y1 * pw
            val rowOffset = y * width * 4

            for (x in 0 until width) {
                val fx = (x * xScale).coerceIn(0f, (pw - 1).toFloat())
                val x0 = fx.toInt()
                val x1 = min(pw - 1, x0 + 1)
                val tx = fx - x0

                val top = maskFloats[mRow0 + x0] + (maskFloats[mRow0 + x1] - maskFloats[mRow0 + x0]) * tx
                val bot = maskFloats[mRow1 + x0] + (maskFloats[mRow1 + x1] - maskFloats[mRow1 + x0]) * tx
                val rawFg = (top + (bot - top) * ty).coerceIn(0f, 1f)
                if (rawFg >= 0.98f) continue
                val tFg = ((rawFg - 0.10f) / 0.80f).coerceIn(0f, 1f)
                val fgAlpha = tFg * tFg * (3f - 2f * tFg)

                val idx = rowOffset + x * 4
                val invFg = 1f - fgAlpha
                fullRgba[idx] = ((fullRgba[idx].toInt() and 0xFF) * fgAlpha + (bgRgba[idx].toInt() and 0xFF) * invFg).roundToInt().coerceIn(0, 255).toByte()
                fullRgba[idx + 1] = ((fullRgba[idx + 1].toInt() and 0xFF) * fgAlpha + (bgRgba[idx + 1].toInt() and 0xFF) * invFg).roundToInt().coerceIn(0, 255).toByte()
                fullRgba[idx + 2] = ((fullRgba[idx + 2].toInt() and 0xFF) * fgAlpha + (bgRgba[idx + 2].toInt() and 0xFF) * invFg).roundToInt().coerceIn(0, 255).toByte()
            }
        }
    }

    /// Fast O(1)-per-pixel separable box blur for scalar float falloff fields.
    private fun blurFloatFieldInPlace(field: FloatArray, w: Int, h: Int, radius: Int, passes: Int) {
        if (radius <= 0 || passes <= 0) return
        val tmp = FloatArray(w * h)
        val div = (radius * 2 + 1).toFloat()
        repeat(passes) {
            for (y in 0 until h) {
                val row = y * w
                var sum = field[row] * (radius + 1)
                for (k in 1..radius) sum += field[row + min(w - 1, k)]
                for (x in 0 until w) {
                    tmp[row + x] = sum / div
                    sum += field[row + min(w - 1, x + radius + 1)] - field[row + max(0, x - radius)]
                }
            }
            for (x in 0 until w) {
                var sum = tmp[x] * (radius + 1)
                for (k in 1..radius) sum += tmp[min(h - 1, k) * w + x]
                for (y in 0 until h) {
                    field[y * w + x] = sum / div
                    sum += tmp[min(h - 1, y + radius + 1) * w + x] - tmp[max(0, y - radius) * w + x]
                }
            }
        }
    }

    /// Keeps only dominant 4-connected foreground regions (area >= max(3%, 45% of largest))
    /// so stray desk props and detached background people fall into natural background bokeh.
    private fun filterDominantSubjectComponents(mask: FloatArray, w: Int, h: Int) {
        val len = w * h
        val labels = IntArray(len)
        val queue = IntArray(len)
        val areas = ArrayList<Int>(8)
        areas.add(0) // 1-based label indexing
        var maxArea = 0
        var nextLabel = 1

        for (i in 0 until len) {
            if (labels[i] != 0 || mask[i] <= 0.35f) continue
            val label = nextLabel++
            var head = 0
            var tail = 0
            queue[tail++] = i
            labels[i] = label
            while (head < tail) {
                val cur = queue[head++]
                val x = cur % w
                val y = cur / w
                if (x > 0) {
                    val nb = cur - 1
                    if (labels[nb] == 0 && mask[nb] > 0.35f) {
                        labels[nb] = label
                        queue[tail++] = nb
                    }
                }
                if (x + 1 < w) {
                    val nb = cur + 1
                    if (labels[nb] == 0 && mask[nb] > 0.35f) {
                        labels[nb] = label
                        queue[tail++] = nb
                    }
                }
                if (y > 0) {
                    val nb = cur - w
                    if (labels[nb] == 0 && mask[nb] > 0.35f) {
                        labels[nb] = label
                        queue[tail++] = nb
                    }
                }
                if (y + 1 < h) {
                    val nb = cur + w
                    if (labels[nb] == 0 && mask[nb] > 0.35f) {
                        labels[nb] = label
                        queue[tail++] = nb
                    }
                }
            }
            areas.add(tail)
            if (tail > maxArea) maxArea = tail
        }

        if (areas.size <= 2 || maxArea <= 0) return
        val minKeep = max((len * 0.03).toInt(), (maxArea * 0.45).toInt())
        val keep = BooleanArray(areas.size)
        var anyKept = false
        for (lbl in 1 until areas.size) {
            if (areas[lbl] >= minKeep) {
                keep[lbl] = true
                anyKept = true
            }
        }
        if (!anyKept) return

        // Expand kept mask outward by 3px so soft ML Kit hair/shoulder feathers stay intact
        // while soft fringes around dropped distant/tiny regions are removed cleanly.
        var nearKept = BooleanArray(len) { i ->
            val lbl = labels[i]
            lbl != 0 && keep[lbl]
        }
        repeat(3) {
            val next = nearKept.copyOf()
            for (y in 0 until h) {
                val row = y * w
                for (x in 0 until w) {
                    val idx = row + x
                    if (nearKept[idx]) continue
                    if ((x > 0 && nearKept[idx - 1]) ||
                        (x + 1 < w && nearKept[idx + 1]) ||
                        (y > 0 && nearKept[idx - w]) ||
                        (y + 1 < h && nearKept[idx + w])
                    ) {
                        next[idx] = true
                    }
                }
            }
            nearKept = next
        }

        for (i in 0 until len) {
            if (!nearKept[i]) {
                mask[i] = 0f
            }
        }
    }

    /// Background-only normalized convolution blur: premultiplies RGB by background weight `w`,
    /// blurs (R*w, G*w, B*w, w) together, then divides by blurred `w` so foreground subject colors
    /// never bleed into the background as bright or dark halos.
    private fun blurBackgroundNormalizedInPlace(
        pixels: IntArray,
        weights: FloatArray,
        w: Int,
        h: Int,
        radius: Int,
        passes: Int,
        boostHighlights: Boolean
    ) {
        val len = w * h
        val r = FloatArray(len)
        val g = FloatArray(len)
        val b = FloatArray(len)
        val a = FloatArray(len)
        for (i in 0 until len) {
            val c = pixels[i]
            val wt = weights[i]
            var pr = ((c shr 16) and 0xFF).toFloat()
            var pg = ((c shr 8) and 0xFF).toFloat()
            var pb = (c and 0xFF).toFloat()
            if (boostHighlights && wt > 0.25f) {
                val lum = 0.299f * pr + 0.587f * pg + 0.114f * pb
                if (lum > 215f) {
                    val gain = 1f + ((lum - 215f) / 40f) * 0.18f
                    pr *= gain
                    pg *= gain
                    pb *= gain
                }
            }
            r[i] = pr * wt
            g[i] = pg * wt
            b[i] = pb * wt
            a[i] = wt
        }

        val tmpR = FloatArray(len)
        val tmpG = FloatArray(len)
        val tmpB = FloatArray(len)
        val tmpA = FloatArray(len)
        val div = (radius * 2 + 1).toFloat()

        repeat(passes) {
            // Horizontal pass (prefix sum for O(1) per pixel)
            for (y in 0 until h) {
                val row = y * w
                var sr = r[row] * (radius + 1)
                var sg = g[row] * (radius + 1)
                var sb = b[row] * (radius + 1)
                var sa = a[row] * (radius + 1)
                for (k in 1..radius) {
                    val idx = row + min(w - 1, k)
                    sr += r[idx]
                    sg += g[idx]
                    sb += b[idx]
                    sa += a[idx]
                }
                for (x in 0 until w) {
                    tmpR[row + x] = sr / div
                    tmpG[row + x] = sg / div
                    tmpB[row + x] = sb / div
                    tmpA[row + x] = sa / div
                    val addIdx = row + min(w - 1, x + radius + 1)
                    val remIdx = row + max(0, x - radius)
                    sr += r[addIdx] - r[remIdx]
                    sg += g[addIdx] - g[remIdx]
                    sb += b[addIdx] - b[remIdx]
                    sa += a[addIdx] - a[remIdx]
                }
            }
            // Vertical pass
            for (x in 0 until w) {
                var sr = tmpR[x] * (radius + 1)
                var sg = tmpG[x] * (radius + 1)
                var sb = tmpB[x] * (radius + 1)
                var sa = tmpA[x] * (radius + 1)
                for (k in 1..radius) {
                    val idx = min(h - 1, k) * w + x
                    sr += tmpR[idx]
                    sg += tmpG[idx]
                    sb += tmpB[idx]
                    sa += tmpA[idx]
                }
                for (y in 0 until h) {
                    val idx = y * w + x
                    r[idx] = sr / div
                    g[idx] = sg / div
                    b[idx] = sb / div
                    a[idx] = sa / div
                    val addIdx = min(h - 1, y + radius + 1) * w + x
                    val remIdx = max(0, y - radius) * w + x
                    sr += tmpR[addIdx] - tmpR[remIdx]
                    sg += tmpG[addIdx] - tmpG[remIdx]
                    sb += tmpB[addIdx] - tmpB[remIdx]
                    sa += tmpA[addIdx] - tmpA[remIdx]
                }
            }
        }

        for (i in 0 until len) {
            val wt = a[i]
            if (wt > 0.004f) {
                val ir = (r[i] / wt).roundToInt().coerceIn(0, 255)
                val ig = (g[i] / wt).roundToInt().coerceIn(0, 255)
                val ib = (b[i] / wt).roundToInt().coerceIn(0, 255)
                pixels[i] = (0xFF shl 24) or (ir shl 16) or (ig shl 8) or ib
            }
        }
    }

    private fun encodeRgbaToJpeg(
        rawPath: String,
        width: Int,
        height: Int,
        outputPath: String,
        quality: Int
    ) {
        val rawBytes = File(rawPath).readBytes()
        val expected = width * height * 4
        if (rawBytes.size != expected) {
            throw IllegalStateException("Unexpected RGBA buffer size: ${rawBytes.size} vs $expected")
        }

        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rawBytes))
            FileOutputStream(outputPath).use { out ->
                if (!bitmap.compress(Bitmap.CompressFormat.JPEG, quality, out)) {
                    throw IllegalStateException("Bitmap.compress failed")
                }
            }
        } finally {
            bitmap.recycle()
        }
    }

    // MARK: - Reliable Scoped-Storage Android MediaStore Saver (API 24–36+)

    private fun saveMediaToAndroidGallery(filePath: String, isVideo: Boolean) {
        val srcFile = File(filePath)
        if (!srcFile.exists()) {
            throw IllegalStateException("File hasil kamera tidak ditemukan: $filePath")
        }

        val mimeType = if (isVideo) "video/mp4" else "image/jpeg"
        val displayName = srcFile.name

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val collection = if (isVideo) {
                MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            }
            val relativePath = if (isVideo) {
                "${Environment.DIRECTORY_MOVIES}/VintageCamera"
            } else {
                "${Environment.DIRECTORY_DCIM}/VintageCamera"
            }
            val nowMillis = System.currentTimeMillis()
            val nowSeconds = nowMillis / 1000L
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                put(MediaStore.MediaColumns.DATE_TAKEN, nowMillis)
                put(MediaStore.MediaColumns.DATE_ADDED, nowSeconds)
                put(MediaStore.MediaColumns.DATE_MODIFIED, nowSeconds)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }

            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(collection, values)
                ?: throw IllegalStateException("MediaStore gagal membuat entry galeri.")

            try {
                resolver.openOutputStream(uri)?.use { out ->
                    srcFile.inputStream().use { input ->
                        input.copyTo(out)
                    }
                } ?: throw IllegalStateException("Gagal membuka output stream MediaStore.")

                val doneMillis = System.currentTimeMillis()
                val doneSeconds = doneMillis / 1000L
                val publishValues = ContentValues().apply {
                    put(MediaStore.MediaColumns.DATE_TAKEN, doneMillis)
                    put(MediaStore.MediaColumns.DATE_MODIFIED, doneSeconds)
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                resolver.update(uri, publishValues, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        } else {
            val baseDir = Environment.getExternalStoragePublicDirectory(
                if (isVideo) Environment.DIRECTORY_MOVIES else Environment.DIRECTORY_DCIM
            )
            val targetDir = File(baseDir, "VintageCamera")
            if (!targetDir.exists()) targetDir.mkdirs()
            val destFile = File(targetDir, displayName)
            srcFile.copyTo(destFile, overwrite = true)
            MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(destFile.absolutePath),
                arrayOf(mimeType),
                null
            )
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
            val captureOrientation = (args["captureOrientation"] as? String) ?: "portraitUp"
            // Media3 ScaleAndRotateTransformation uses counter-clockwise positive degrees.
            val physicalVideoCcwDeg = when (captureOrientation) {
                "landscapeLeft" -> 90f
                "landscapeRight" -> 270f
                "portraitDown" -> 180f
                else -> 0f
            }
            val swapVideoDims = (captureOrientation == "landscapeLeft" || captureOrientation == "landscapeRight")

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
                if (swapVideoDims) {
                    val tmp = orientedW
                    orientedW = orientedH
                    orientedH = tmp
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

            // 0. Rotate frames upright using physical capture orientation before cropping.
            if (physicalVideoCcwDeg != 0f) {
                videoEffects.add(
                    ScaleAndRotateTransformation.Builder()
                        .setRotationDegrees(physicalVideoCcwDeg)
                        .build()
                )
            }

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
                        android.util.Log.w(
                            "VintageCamera",
                            "Media3 vintage video render failed, saving raw clip: ${exportException.message}",
                            exportException
                        )
                        if (!replied) {
                            replied = true
                            // Graceful fallback to raw video so recording is not lost.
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
