import Flutter
import AVFoundation
import UIKit

@available(iOS 13.0, *)
public class DualCameraPlugin: NSObject, FlutterPlugin {

    private static let TAG = "DualCameraPlugin"
    private static let CHANNEL_NAME = "com.yourapp/dual_camera"
    private static let EVENT_CHANNEL_NAME = "com.yourapp/dual_camera_preview"

    private var multiCamSession: AVCaptureMultiCamSession?
    private var frontCameraInput: AVCaptureDeviceInput?
    private var backCameraInput: AVCaptureDeviceInput?

    private var frontMovieOutput: AVCaptureMovieFileOutput?
    private var backMovieOutput: AVCaptureMovieFileOutput?

    private var frontVideoOutput: AVCaptureVideoDataOutput?
    private var backVideoOutput: AVCaptureVideoDataOutput?

    private var frontTextureId: Int64 = 0
    private var backTextureId: Int64 = 0

    private var textureRegistry: FlutterTextureRegistry?
    private var frontTexture: VideoTexture?
    private var backTexture: VideoTexture?

    private var frontOutputURL: URL?
    private var backOutputURL: URL?

    private var recordingDelegate: RecordingDelegate?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: CHANNEL_NAME,
            binaryMessenger: registrar.messenger()
        )

        let instance = DualCameraPlugin()
        instance.textureRegistry = registrar.textures()

        registrar.addMethodCallDelegate(instance, channel: channel)

        print("\(TAG): Plugin registered")
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "checkSupport":
            checkConcurrentCameraSupport(result: result)

        case "initializeCameras":
            initializeCameras(result: result)

        case "getTextureIds":
            getTextureIds(result: result)

        case "startRecording":
            if let args = call.arguments as? [String: Any] {
                startRecording(args: args, result: result)
            } else {
                result(FlutterError(code: "ARGS_ERROR", message: "Invalid arguments", details: nil))
            }

        case "stopRecording":
            stopRecording(result: result)

        case "dispose":
            dispose(result: result)

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func checkConcurrentCameraSupport(result: @escaping FlutterResult) {
        if #available(iOS 13.0, *) {
            let isSupported = AVCaptureMultiCamSession.isMultiCamSupported
            print("\(DualCameraPlugin.TAG): Multi-camera support: \(isSupported)")
            result(isSupported)
        } else {
            print("\(DualCameraPlugin.TAG): iOS version too old for multi-camera")
            result(false)
        }
    }

    private func initializeCameras(result: @escaping FlutterResult) {
        guard AVCaptureMultiCamSession.isMultiCamSupported else {
            result(FlutterError(
                code: "NOT_SUPPORTED",
                message: "Multi-camera not supported on this device",
                details: nil
            ))
            return
        }

        multiCamSession = AVCaptureMultiCamSession()

        // Find cameras
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera],
            mediaType: .video,
            position: .unspecified
        )

        var frontCamera: AVCaptureDevice?
        var backCamera: AVCaptureDevice?

        for device in discoverySession.devices {
            if device.position == .front {
                frontCamera = device
            } else if device.position == .back {
                backCamera = device
            }
        }

        guard let front = frontCamera, let back = backCamera else {
            result(FlutterError(
                code: "CAMERA_NOT_FOUND",
                message: "Front or back camera not found",
                details: nil
            ))
            return
        }

        do {
            // Configure front camera
            let frontInput = try AVCaptureDeviceInput(device: front)
            if multiCamSession!.canAddInput(frontInput) {
                multiCamSession!.addInputWithNoConnections(frontInput)
                frontCameraInput = frontInput
                print("\(DualCameraPlugin.TAG): Front camera input added")
            }

            // Configure back camera
            let backInput = try AVCaptureDeviceInput(device: back)
            if multiCamSession!.canAddInput(backInput) {
                multiCamSession!.addInputWithNoConnections(backInput)
                backCameraInput = backInput
                print("\(DualCameraPlugin.TAG): Back camera input added")
            }

            // Setup video outputs for preview
            setupVideoOutputs()

            // Setup movie outputs for recording
            setupMovieOutputs()

            // Create connections
            setupConnections()

            // Create textures for Flutter
            setupTextures()

            // Start session
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.multiCamSession?.startRunning()
                print("\(DualCameraPlugin.TAG): Multi-camera session started")
            }

            result(["status": "initialized"])

        } catch {
            result(FlutterError(
                code: "INIT_ERROR",
                message: error.localizedDescription,
                details: nil
            ))
        }
    }

    private func setupVideoOutputs() {
        // Front camera video output
        frontVideoOutput = AVCaptureVideoDataOutput()
        frontVideoOutput?.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        frontVideoOutput?.alwaysDiscardsLateVideoFrames = true

        if multiCamSession!.canAddOutput(frontVideoOutput!) {
            multiCamSession!.addOutputWithNoConnections(frontVideoOutput!)
        }

        // Back camera video output
        backVideoOutput = AVCaptureVideoDataOutput()
        backVideoOutput?.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        backVideoOutput?.alwaysDiscardsLateVideoFrames = true

        if multiCamSession!.canAddOutput(backVideoOutput!) {
            multiCamSession!.addOutputWithNoConnections(backVideoOutput!)
        }
    }

    private func setupMovieOutputs() {
        frontMovieOutput = AVCaptureMovieFileOutput()
        backMovieOutput = AVCaptureMovieFileOutput()

        if multiCamSession!.canAddOutput(frontMovieOutput!) {
            multiCamSession!.addOutputWithNoConnections(frontMovieOutput!)
        }

        if multiCamSession!.canAddOutput(backMovieOutput!) {
            multiCamSession!.addOutputWithNoConnections(backMovieOutput!)
        }
    }

    private func setupConnections() {
        guard let session = multiCamSession,
              let frontInput = frontCameraInput,
              let backInput = backCameraInput else { return }

        // Front camera connections
        if let frontVideoPort = frontInput.ports(
            for: .video,
            sourceDeviceType: .builtInWideAngleCamera,
            sourceDevicePosition: .front
        ).first {
            // Preview connection
            let frontPreviewConnection = AVCaptureConnection(
                inputPorts: [frontVideoPort],
                output: frontVideoOutput!
            )
            if session.canAddConnection(frontPreviewConnection) {
                session.addConnection(frontPreviewConnection)
                print("\(DualCameraPlugin.TAG): Front preview connection added")
            }

            // Recording connection
            let frontRecordConnection = AVCaptureConnection(
                inputPorts: [frontVideoPort],
                output: frontMovieOutput!
            )
            if session.canAddConnection(frontRecordConnection) {
                session.addConnection(frontRecordConnection)
                print("\(DualCameraPlugin.TAG): Front recording connection added")
            }
        }

        // Back camera connections
        if let backVideoPort = backInput.ports(
            for: .video,
            sourceDeviceType: .builtInWideAngleCamera,
            sourceDevicePosition: .back
        ).first {
            // Preview connection
            let backPreviewConnection = AVCaptureConnection(
                inputPorts: [backVideoPort],
                output: backVideoOutput!
            )
            if session.canAddConnection(backPreviewConnection) {
                session.addConnection(backPreviewConnection)
                print("\(DualCameraPlugin.TAG): Back preview connection added")
            }

            // Recording connection
            let backRecordConnection = AVCaptureConnection(
                inputPorts: [backVideoPort],
                output: backMovieOutput!
            )
            if session.canAddConnection(backRecordConnection) {
                session.addConnection(backRecordConnection)
                print("\(DualCameraPlugin.TAG): Back recording connection added")
            }
        }
    }

    private func setupTextures() {
        guard let registry = textureRegistry else { return }

        // Front camera texture
        frontTexture = VideoTexture()
        frontTextureId = registry.register(frontTexture!)

        let videoQueue = DispatchQueue(label: "com.example.dual_camera.front.video")
        frontVideoOutput?.setSampleBufferDelegate(frontTexture, queue: videoQueue)

        // Back camera texture
        backTexture = VideoTexture()
        backTextureId = registry.register(backTexture!)

        let backVideoQueue = DispatchQueue(label: "com.example.dual_camera.back.video")
        backVideoOutput?.setSampleBufferDelegate(backTexture, queue: backVideoQueue)

        print("\(DualCameraPlugin.TAG): Textures created - Front: \(frontTextureId), Back: \(backTextureId)")
    }

    private func getTextureIds(result: @escaping FlutterResult) {
        result([
            "front": frontTextureId,
            "back": backTextureId
        ])
    }

    private func startRecording(args: [String: Any], result: @escaping FlutterResult) {
        guard let frontPath = args["frontCameraPath"] as? String,
              let backPath = args["backCameraPath"] as? String else {
            result(FlutterError(
                code: "PATH_ERROR",
                message: "Video paths not provided",
                details: nil
            ))
            return
        }

        frontOutputURL = URL(fileURLWithPath: frontPath)
        backOutputURL = URL(fileURLWithPath: backPath)

        recordingDelegate = RecordingDelegate()

        // Start recording on both cameras
        if let frontOutput = frontMovieOutput, let frontURL = frontOutputURL {
            frontOutput.startRecording(to: frontURL, recordingDelegate: recordingDelegate!)
            print("\(DualCameraPlugin.TAG): Front camera recording started")
        }

        if let backOutput = backMovieOutput, let backURL = backOutputURL {
            backOutput.startRecording(to: backURL, recordingDelegate: recordingDelegate!)
            print("\(DualCameraPlugin.TAG): Back camera recording started")
        }

        result(true)
    }

    private func stopRecording(result: @escaping FlutterResult) {
        frontMovieOutput?.stopRecording()
        backMovieOutput?.stopRecording()

        // Wait a bit for files to be written
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }

            result([
                "front": self.frontOutputURL?.path ?? "",
                "back": self.backOutputURL?.path ?? ""
            ])

            print("\(DualCameraPlugin.TAG): Recording stopped")
        }
    }

    private func dispose(result: @escaping FlutterResult) {
        multiCamSession?.stopRunning()

        if let frontId = frontTexture {
            textureRegistry?.unregisterTexture(frontTextureId)
        }
        if let backId = backTexture {
            textureRegistry?.unregisterTexture(backTextureId)
        }

        multiCamSession = nil
        frontCameraInput = nil
        backCameraInput = nil
        frontMovieOutput = nil
        backMovieOutput = nil
        frontVideoOutput = nil
        backVideoOutput = nil

        print("\(DualCameraPlugin.TAG): Resources disposed")
        result(nil)
    }
}

// Video Texture for Flutter rendering
@available(iOS 13.0, *)
class VideoTexture: NSObject, FlutterTexture, AVCaptureVideoDataOutputSampleBufferDelegate {
    private var latestPixelBuffer: CVPixelBuffer?
    private var textureRegistry: FlutterTextureRegistry?

    func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
        guard let pixelBuffer = latestPixelBuffer else {
            return nil
        }
        return Unmanaged.passRetained(pixelBuffer)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        latestPixelBuffer = pixelBuffer
        textureRegistry?.textureFrameAvailable(self.hash)
    }

    func setTextureRegistry(_ registry: FlutterTextureRegistry) {
        self.textureRegistry = registry
    }
}

// Recording Delegate
@available(iOS 13.0, *)
class RecordingDelegate: NSObject, AVCaptureFileOutputRecordingDelegate {
    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        if let error = error {
            print("Recording error: \(error.localizedDescription)")
        } else {
            print("Recording finished: \(outputFileURL.path)")
        }
    }
}
