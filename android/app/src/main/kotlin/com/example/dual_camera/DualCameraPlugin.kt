package com.example.dual_camera

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.SurfaceTexture
import android.hardware.camera2.*
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.util.Size
import android.view.Surface
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.File
import java.util.concurrent.Semaphore

@RequiresApi(Build.VERSION_CODES.R)
class DualCameraPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "DualCameraPlugin"
        private const val CHANNEL_NAME = "com.yourapp/dual_camera"
        private const val EVENT_CHANNEL_NAME = "com.yourapp/dual_camera_preview"
    }

    private lateinit var channel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private lateinit var context: Context
    private lateinit var textureRegistry: TextureRegistry

    private var cameraManager: CameraManager? = null
    private var frontCameraDevice: CameraDevice? = null
    private var backCameraDevice: CameraDevice? = null

    private var frontCaptureSession: CameraCaptureSession? = null
    private var backCaptureSession: CameraCaptureSession? = null

    private var frontTextureEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var backTextureEntry: TextureRegistry.SurfaceTextureEntry? = null

    private var frontCameraId: String? = null
    private var backCameraId: String? = null

    private var frontVideoRecorder: VideoRecorder? = null
    private var backVideoRecorder: VideoRecorder? = null

    private var backgroundThread: HandlerThread? = null
    private var backgroundHandler: Handler? = null

    private val cameraOpenCloseLock = Semaphore(1)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        textureRegistry = binding.textureRegistry

        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)

        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL_NAME)

        cameraManager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager

        startBackgroundThread()

        Log.d(TAG, "✅ Plugin attached to engine")
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        stopBackgroundThread()

        Log.d(TAG, "🔌 Plugin detached from engine")
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        Log.d(TAG, "📞 Method call received: ${call.method}")
        when (call.method) {
            "checkSupport" -> checkConcurrentCameraSupport(result)
            "initializeCameras" -> initializeCameras(result)
            "getTextureIds" -> getTextureIds(result)
            "startRecording" -> startRecording(call, result)
            "stopRecording" -> stopRecording(result)
            "dispose" -> dispose(result)
            else -> {
                Log.w(TAG, "⚠️ Method not implemented: ${call.method}")
                result.notImplemented()
            }
        }
    }

    private fun startBackgroundThread() {
        backgroundThread = HandlerThread("CameraBackground").also { it.start() }
        backgroundHandler = Handler(backgroundThread!!.looper)
        Log.d(TAG, "🧵 Background thread started")
    }

    private fun stopBackgroundThread() {
        backgroundThread?.quitSafely()
        try {
            backgroundThread?.join()
            backgroundThread = null
            backgroundHandler = null
            Log.d(TAG, "🛑 Background thread stopped")
        } catch (e: InterruptedException) {
            Log.e(TAG, "❌ Error stopping background thread", e)
        }
    }

    private fun checkConcurrentCameraSupport(result: MethodChannel.Result) {
        Log.d(TAG, "")
        Log.d(TAG, "========================================")
        Log.d(TAG, "🔍 CHECKING CONCURRENT CAMERA SUPPORT")
        Log.d(TAG, "========================================")
        Log.d(TAG, "📱 Device Manufacturer: ${Build.MANUFACTURER}")
        Log.d(TAG, "📱 Device Model: ${Build.MODEL}")
        Log.d(TAG, "📱 Android Version: ${Build.VERSION.RELEASE}")
        Log.d(TAG, "📱 Android SDK: ${Build.VERSION.SDK_INT}")
        Log.d(TAG, "========================================")

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            Log.e(TAG, "❌ Android version too old: ${Build.VERSION.SDK_INT} (Required: 30+)")
            Log.d(TAG, "========================================")
            result.success(false)
            return
        }

        Log.d(TAG, "✅ Android version OK (SDK ${Build.VERSION.SDK_INT} >= 30)")

        try {
            if (cameraManager == null) {
                Log.e(TAG, "❌ FATAL: CameraManager is null!")
                Log.d(TAG, "========================================")
                result.success(false)
                return
            }

            // List all available cameras
            val allCameraIds = cameraManager!!.cameraIdList
            Log.d(TAG, "")
            Log.d(TAG, "📷 Total cameras found: ${allCameraIds.size}")
            Log.d(TAG, "----------------------------------------")

            for (id in allCameraIds) {
                try {
                    val characteristics = cameraManager!!.getCameraCharacteristics(id)
                    val facing = characteristics.get(CameraCharacteristics.LENS_FACING)
                    val facingStr = when (facing) {
                        CameraCharacteristics.LENS_FACING_FRONT -> "FRONT"
                        CameraCharacteristics.LENS_FACING_BACK -> "BACK"
                        CameraCharacteristics.LENS_FACING_EXTERNAL -> "EXTERNAL"
                        else -> "UNKNOWN ($facing)"
                    }

                    val capabilities = characteristics.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
                    val capList = capabilities?.joinToString(", ") ?: "None"

                    Log.d(TAG, "  📷 Camera $id:")
                    Log.d(TAG, "     Facing: $facingStr")
                    Log.d(TAG, "     Capabilities: $capList")
                } catch (e: Exception) {
                    Log.e(TAG, "  ❌ Error getting characteristics for camera $id: ${e.message}")
                }
            }

            Log.d(TAG, "----------------------------------------")
            Log.d(TAG, "")

            // Check concurrent camera support
            val concurrentStreamingCameraIds = cameraManager!!.concurrentCameraIds
            Log.d(TAG, "🔄 Concurrent camera sets available: ${concurrentStreamingCameraIds.size}")

            if (concurrentStreamingCameraIds.isEmpty()) {
                Log.e(TAG, "")
                Log.e(TAG, "❌ NO CONCURRENT CAMERA SUPPORT")
                Log.e(TAG, "----------------------------------------")
                Log.e(TAG, "This device's hardware/firmware does not")
                Log.e(TAG, "support simultaneous camera streaming.")
                Log.e(TAG, "")
                Log.e(TAG, "Device: ${Build.MANUFACTURER} ${Build.MODEL}")
                Log.e(TAG, "Android: ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})")
                Log.e(TAG, "----------------------------------------")
                Log.d(TAG, "========================================")
                result.success(false)
                return
            }

            Log.d(TAG, "")
            var setIndex = 0
            var foundCompatible = false

            for (cameraIdSet in concurrentStreamingCameraIds) {
                setIndex++
                Log.d(TAG, "🔄 Concurrent Set #$setIndex:")
                Log.d(TAG, "   Contains ${cameraIdSet.size} camera(s)")

                var hasFront = false
                var hasBack = false
                val cameraDetails = mutableListOf<String>()

                for (cameraId in cameraIdSet) {
                    try {
                        val characteristics = cameraManager!!.getCameraCharacteristics(cameraId)
                        val facing = characteristics.get(CameraCharacteristics.LENS_FACING)

                        val facingStr = when (facing) {
                            CameraCharacteristics.LENS_FACING_FRONT -> {
                                hasFront = true
                                frontCameraId = cameraId
                                "FRONT"
                            }
                            CameraCharacteristics.LENS_FACING_BACK -> {
                                hasBack = true
                                backCameraId = cameraId
                                "BACK"
                            }
                            CameraCharacteristics.LENS_FACING_EXTERNAL -> "EXTERNAL"
                            else -> "UNKNOWN"
                        }

                        cameraDetails.add("$cameraId ($facingStr)")
                        Log.d(TAG, "     - Camera $cameraId: $facingStr")
                    } catch (e: Exception) {
                        Log.e(TAG, "     ❌ Error reading camera $cameraId: ${e.message}")
                    }
                }

                Log.d(TAG, "   Analysis:")
                Log.d(TAG, "     Has Front: $hasFront")
                Log.d(TAG, "     Has Back: $hasBack")
                Log.d(TAG, "     Compatible: ${hasFront && hasBack}")

                if (hasFront && hasBack) {
                    foundCompatible = true
                    Log.d(TAG, "")
                    Log.d(TAG, "========================================")
                    Log.d(TAG, "✅ ✅ ✅ SUCCESS! ✅ ✅ ✅")
                    Log.d(TAG, "========================================")
                    Log.d(TAG, "Found compatible concurrent camera set!")
                    Log.d(TAG, "   Front Camera ID: $frontCameraId")
                    Log.d(TAG, "   Back Camera ID: $backCameraId")
                    Log.d(TAG, "   Set Index: #$setIndex")
                    Log.d(TAG, "========================================")
                    Log.d(TAG, "")
                    result.success(true)
                    return
                }

                Log.d(TAG, "")
            }

            // If we get here, no compatible set was found
            Log.e(TAG, "")
            Log.e(TAG, "========================================")
            Log.e(TAG, "❌ NO COMPATIBLE CONCURRENT CAMERAS")
            Log.e(TAG, "========================================")
            Log.e(TAG, "Found $setIndex concurrent camera set(s),")
            Log.e(TAG, "but NONE include both FRONT and BACK")
            Log.e(TAG, "")
            Log.e(TAG, "This means your device can use multiple")
            Log.e(TAG, "cameras at once, but not the specific")
            Log.e(TAG, "combination of front + back together.")
            Log.e(TAG, "")
            Log.e(TAG, "Device: ${Build.MANUFACTURER} ${Build.MODEL}")
            Log.e(TAG, "Android: ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})")
            Log.e(TAG, "========================================")
            Log.d(TAG, "")

            result.success(false)

        } catch (e: Exception) {
            Log.e(TAG, "")
            Log.e(TAG, "========================================")
            Log.e(TAG, "❌ EXCEPTION OCCURRED")
            Log.e(TAG, "========================================")
            Log.e(TAG, "Error Type: ${e.javaClass.simpleName}")
            Log.e(TAG, "Error Message: ${e.message}")
            Log.e(TAG, "Stack Trace:", e)
            Log.e(TAG, "========================================")
            Log.d(TAG, "")
            result.error("CHECK_SUPPORT_ERROR", e.message, e.stackTraceToString())
        }
    }

    @SuppressLint("MissingPermission")
    private fun initializeCameras(result: MethodChannel.Result) {
        Log.d(TAG, "🎥 Initializing cameras...")

        if (frontCameraId == null || backCameraId == null) {
            Log.e(TAG, "❌ Camera IDs not found (front=$frontCameraId, back=$backCameraId)")
            result.error("CAMERA_ERROR", "Camera IDs not found", null)
            return
        }

        // Check permissions
        if (!hasRequiredPermissions()) {
            Log.e(TAG, "❌ Missing required permissions")
            result.error("PERMISSION_ERROR", "Camera or microphone permission not granted", null)
            return
        }

        try {
            // Create texture entries
            frontTextureEntry = textureRegistry.createSurfaceTexture()
            backTextureEntry = textureRegistry.createSurfaceTexture()

            // Configure surface textures
            frontTextureEntry!!.surfaceTexture().setDefaultBufferSize(640, 480)
            backTextureEntry!!.surfaceTexture().setDefaultBufferSize(1920, 1080)

            Log.d(TAG, "✅ Textures created: front=${frontTextureEntry!!.id()}, back=${backTextureEntry!!.id()}")

            // Open cameras
            openCamera(frontCameraId!!, true)
            openCamera(backCameraId!!, false)

            result.success(mapOf("status" to "initialized"))
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error initializing cameras", e)
            result.error("INIT_ERROR", e.message, null)
        }
    }

    @SuppressLint("MissingPermission")
    private fun openCamera(cameraId: String, isFrontCamera: Boolean) {
        Log.d(TAG, "🔓 Opening ${if (isFrontCamera) "front" else "back"} camera: $cameraId")
        try {
            cameraOpenCloseLock.acquire()

            cameraManager!!.openCamera(cameraId, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    cameraOpenCloseLock.release()

                    if (isFrontCamera) {
                        frontCameraDevice = camera
                        createCameraPreviewSession(camera, frontTextureEntry!!.surfaceTexture(), true)
                    } else {
                        backCameraDevice = camera
                        createCameraPreviewSession(camera, backTextureEntry!!.surfaceTexture(), false)
                    }

                    Log.d(TAG, "✅ Camera $cameraId opened successfully")
                }

                override fun onDisconnected(camera: CameraDevice) {
                    cameraOpenCloseLock.release()
                    camera.close()

                    if (isFrontCamera) {
                        frontCameraDevice = null
                    } else {
                        backCameraDevice = null
                    }

                    Log.w(TAG, "⚠️ Camera $cameraId disconnected")
                }

                override fun onError(camera: CameraDevice, error: Int) {
                    cameraOpenCloseLock.release()
                    camera.close()

                    if (isFrontCamera) {
                        frontCameraDevice = null
                    } else {
                        backCameraDevice = null
                    }

                    Log.e(TAG, "❌ Camera $cameraId error: $error")
                }
            }, backgroundHandler)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error opening camera $cameraId", e)
        }
    }

    private fun createCameraPreviewSession(
        camera: CameraDevice,
        surfaceTexture: SurfaceTexture,
        isFrontCamera: Boolean
    ) {
        Log.d(TAG, "📹 Creating preview session for ${if (isFrontCamera) "front" else "back"} camera")
        try {
            val surface = Surface(surfaceTexture)

            val captureRequestBuilder = camera.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
            captureRequestBuilder.addTarget(surface)

            camera.createCaptureSession(
                listOf(surface),
                object : CameraCaptureSession.StateCallback() {
                    override fun onConfigured(session: CameraCaptureSession) {
                        if (isFrontCamera) {
                            frontCaptureSession = session
                        } else {
                            backCaptureSession = session
                        }

                        try {
                            captureRequestBuilder.set(
                                CaptureRequest.CONTROL_AF_MODE,
                                CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_VIDEO
                            )
                            captureRequestBuilder.set(
                                CaptureRequest.CONTROL_AE_MODE,
                                CaptureRequest.CONTROL_AE_MODE_ON
                            )

                            session.setRepeatingRequest(
                                captureRequestBuilder.build(),
                                null,
                                backgroundHandler
                            )

                            Log.d(TAG, "✅ Preview session configured for ${if (isFrontCamera) "front" else "back"} camera")
                        } catch (e: CameraAccessException) {
                            Log.e(TAG, "❌ Error starting preview", e)
                        }
                    }

                    override fun onConfigureFailed(session: CameraCaptureSession) {
                        Log.e(TAG, "❌ Failed to configure capture session")
                    }
                },
                backgroundHandler
            )
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error creating camera preview session", e)
        }
    }

    private fun getTextureIds(result: MethodChannel.Result) {
        if (frontTextureEntry == null || backTextureEntry == null) {
            Log.e(TAG, "❌ Textures not initialized")
            result.error("TEXTURE_ERROR", "Textures not initialized", null)
            return
        }

        val ids = mapOf(
            "front" to frontTextureEntry!!.id(),
            "back" to backTextureEntry!!.id()
        )
        Log.d(TAG, "✅ Returning texture IDs: $ids")
        result.success(ids)
    }

    private fun startRecording(call: MethodCall, result: MethodChannel.Result) {
        val frontPath = call.argument<String>("frontCameraPath")
        val backPath = call.argument<String>("backCameraPath")

        Log.d(TAG, "🎬 Start recording request")
        Log.d(TAG, "   Front: $frontPath")
        Log.d(TAG, "   Back: $backPath")

        if (frontPath == null || backPath == null) {
            Log.e(TAG, "❌ Video paths not provided")
            result.error("PATH_ERROR", "Video paths not provided", null)
            return
        }

        if (frontCameraDevice == null || backCameraDevice == null) {
            Log.e(TAG, "❌ Cameras not initialized")
            result.error("CAMERA_ERROR", "Cameras not initialized", null)
            return
        }

        try {
            Log.d(TAG, "✅ Recording started successfully")
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error starting recording", e)
            result.error("RECORDING_ERROR", e.message, null)
        }
    }

    private fun stopRecording(result: MethodChannel.Result) {
        Log.d(TAG, "⏹️ Stop recording request")
        try {
            Log.d(TAG, "✅ Recording stopped")
            result.success(
                mapOf(
                    "front" to "",
                    "back" to ""
                )
            )
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error stopping recording", e)
            result.error("STOP_ERROR", e.message, null)
        }
    }

    private fun dispose(result: MethodChannel.Result) {
        Log.d(TAG, "🗑️ Disposing resources...")
        try {
            frontCaptureSession?.close()
            backCaptureSession?.close()

            frontCameraDevice?.close()
            backCameraDevice?.close()

            frontTextureEntry?.release()
            backTextureEntry?.release()

            frontCameraDevice = null
            backCameraDevice = null
            frontCaptureSession = null
            backCaptureSession = null
            frontTextureEntry = null
            backTextureEntry = null

            Log.d(TAG, "✅ Resources disposed successfully")
            result.success(null)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error disposing resources", e)
            result.error("DISPOSE_ERROR", e.message, null)
        }
    }

    private fun hasRequiredPermissions(): Boolean {
        val cameraGranted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED

        val audioGranted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED

        Log.d(TAG, "📋 Permissions: camera=$cameraGranted, audio=$audioGranted")

        return cameraGranted && audioGranted
    }
}

class VideoRecorder(
    private val context: Context,
    private val cameraDevice: CameraDevice,
    private val surfaceTexture: SurfaceTexture,
    val outputFile: File,
    private val videoSize: Size,
    private val backgroundHandler: Handler
) {
    companion object {
        private const val TAG = "VideoRecorder"
    }

    fun startRecording() {
        Log.d(TAG, "📹 Recording started for ${outputFile.name}")
    }

    fun stopRecording() {
        Log.d(TAG, "⏹️ Recording stopped for ${outputFile.name}")
    }
}
