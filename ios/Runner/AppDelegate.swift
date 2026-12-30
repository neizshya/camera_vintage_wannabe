import AVFoundation
import CoreImage
import CoreLocation
import Flutter
import ImageIO
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let metadataHandler = PhotoMetadataHandler()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let channel = FlutterMethodChannel(
      name: "com.neizshya.vintagecamera/metadata",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.metadataHandler.handle(call: call, result: result)
    }

    let orientationChannel = FlutterEventChannel(
      name: "com.neizshya.vintagecamera/orientation",
      binaryMessenger: messenger
    )
    orientationChannel.setStreamHandler(metadataHandler)
  }
}

/// Handles CoreLocation geotagging, lossless ImageIO EXIF/GPS photo injection,
/// and GPU-accelerated AVFoundation + CoreImage vintage video rendering.
private final class PhotoMetadataHandler: NSObject, CLLocationManagerDelegate, FlutterStreamHandler {
  private let locationManager = CLLocationManager()
  private var latestLocation: CLLocation?
  private let depthCapturer = DepthPhotoCapturer()
  private var orientationSink: FlutterEventSink?
  private var lastPhysicalOrientation: UIDeviceOrientation = .portrait
  private lazy var photoGpuContext: CIContext = {
    let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    return CIContext(options: [
      .workingColorSpace: cs,
      .outputColorSpace: cs,
      .useSoftwareRenderer: false,
      .cacheIntermediates: false,
    ])
  }()

  override init() {
    super.init()
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    locationManager.distanceFilter = 20
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleOrientationChanged),
      name: UIDevice.orientationDidChangeNotification,
      object: nil
    )
    handleOrientationChanged()
    // Seed fallback orientation from active interface orientation when device
    // starts flat/unknown (e.g. launched directly in landscape or upside-down).
    if lastPhysicalOrientation == .portrait {
      let iface = currentInterfaceOrientation()
      switch iface {
      case .portraitUpsideDown: lastPhysicalOrientation = .portraitUpsideDown
      case .landscapeLeft: lastPhysicalOrientation = .landscapeRight
      case .landscapeRight: lastPhysicalOrientation = .landscapeLeft
      default: break
      }
      depthCapturer.updateFallbackOrientation(lastPhysicalOrientation)
    }
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  private func currentInterfaceOrientation() -> UIInterfaceOrientation {
    guard Thread.isMainThread else { return .portrait }
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
      ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    return scene?.interfaceOrientation ?? .portrait
  }

  private func orientationName(for orientation: UIDeviceOrientation) -> String {
    switch orientation {
    case .portraitUpsideDown: return "portraitDown"
    case .landscapeLeft: return "landscapeLeft"
    case .landscapeRight: return "landscapeRight"
    default: return "portraitUp"
    }
  }

  private func cgOrientation(forDevice orientation: UIDeviceOrientation) -> CGImagePropertyOrientation {
    switch orientation {
    case .portraitUpsideDown: return .down
    case .landscapeLeft: return .left
    case .landscapeRight: return .right
    default: return .up
    }
  }

  private func cgOrientation(forName name: String) -> CGImagePropertyOrientation {
    switch name {
    case "portraitDown": return .down
    case "landscapeLeft": return .left
    case "landscapeRight": return .right
    default: return .up
    }
  }

  @objc private func handleOrientationChanged() {
    let current = UIDevice.current.orientation
    guard current == .portrait || current == .portraitUpsideDown
      || current == .landscapeLeft || current == .landscapeRight else {
      return
    }
    if current != lastPhysicalOrientation {
      lastPhysicalOrientation = current
      depthCapturer.updateFallbackOrientation(current)
    }
    // Emit even when orientation matches last value if interfaceOrientation changed asynchronously.
    orientationSink?(orientationName(for: lastPhysicalOrientation))
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    orientationSink = events
    events(orientationName(for: lastPhysicalOrientation))
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    orientationSink = nil
    return nil
  }

  func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "requestLocationPermission":
      requestLocationAccess()
      result(true)

    case "embedExifMetadata":
      guard let args = call.arguments as? [String: Any],
            let filePath = args["filePath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing filePath", details: nil))
        return
      }
      let success = embedMetadata(filePath: filePath, args: args)
      result(success)

    case "renderVintagePhoto":
      guard let args = call.arguments as? [String: Any],
            let sourcePath = args["sourcePath"] as? String,
            let outputPath = args["outputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing photo paths", details: nil))
        return
      }
      renderVintagePhoto(sourcePath: sourcePath, outputPath: outputPath, args: args, result: result)

    case "renderVintageVideo":
      guard let args = call.arguments as? [String: Any],
            let sourcePath = args["sourcePath"] as? String,
            let outputPath = args["outputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing video paths", details: nil))
        return
      }
      renderVintageVideo(sourcePath: sourcePath, outputPath: outputPath, args: args, result: result)

    case "decodePhotoToRgba":
      guard let args = call.arguments as? [String: Any],
            let sourcePath = args["sourcePath"] as? String,
            let outputRawPath = args["outputRawPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing decode paths", details: nil))
        return
      }
      let maxLongEdge = (args["maxLongEdge"] as? Int) ?? 2048
      decodePhotoToRgba(
        sourcePath: sourcePath,
        outputRawPath: outputRawPath,
        maxLongEdge: maxLongEdge,
        result: result
      )

    case "encodeRgbaToJpeg":
      guard let args = call.arguments as? [String: Any],
            let rawPath = args["rawPath"] as? String,
            let outputPath = args["outputPath"] as? String,
            let width = args["width"] as? Int,
            let height = args["height"] as? Int else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing encode args", details: nil))
        return
      }
      let quality = (args["quality"] as? Double) ?? 0.92
      encodeRgbaToJpeg(
        rawPath: rawPath,
        width: width,
        height: height,
        outputPath: outputPath,
        quality: quality,
        result: result
      )

    case "getManualCapabilities":
      let args = call.arguments as? [String: Any]
      let cameraId = args?["cameraId"] as? String ?? ""
      result(getManualCapabilities(cameraId: cameraId))

    case "setManualFocus":
      guard let args = call.arguments as? [String: Any],
            let cameraId = args["cameraId"] as? String,
            let position = args["position"] as? Double else {
        result(false)
        return
      }
      result(setManualFocus(cameraId: cameraId, position: position))

    case "resetAutoFocus":
      let args = call.arguments as? [String: Any]
      let cameraId = args?["cameraId"] as? String ?? ""
      result(resetAutoFocus(cameraId: cameraId))

    case "setManualExposure":
      guard let args = call.arguments as? [String: Any],
            let cameraId = args["cameraId"] as? String,
            let iso = args["iso"] as? Double,
            let durationSec = args["durationSec"] as? Double else {
        result(false)
        return
      }
      result(setManualExposure(cameraId: cameraId, iso: iso, durationSec: durationSec))

    case "resetAutoExposure":
      let args = call.arguments as? [String: Any]
      let cameraId = args?["cameraId"] as? String ?? ""
      result(resetAutoExposure(cameraId: cameraId))

    case "hasDepthCamera":
      let args = call.arguments as? [String: Any]
      let isFront = (args?["isFront"] as? Bool) ?? false
      result(depthCapturer.hasDepthCamera(isFront: isFront))

    case "getDeviceOrientation":
      result(orientationName(for: lastPhysicalOrientation))

    case "captureDepthPhoto":
      guard let args = call.arguments as? [String: Any],
            let outputPath = args["outputPath"] as? String,
            let depthOutputPath = args["depthOutputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing depth capture paths", details: nil))
        return
      }
      depthCapturer.capture(
        outputPath: outputPath,
        depthOutputPath: depthOutputPath,
        isFront: (args["isFront"] as? Bool) ?? false,
        zoom: (args["zoom"] as? Double) ?? 1.0,
        flashModeRaw: (args["flashMode"] as? String) ?? "off",
        exposureOffset: (args["exposureOffset"] as? Double) ?? 0.0,
        focusX: args["focusX"] as? Double,
        focusY: args["focusY"] as? Double,
        result: result
      )

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func requestLocationAccess() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      let status = self.locationManager.authorizationStatus
      switch status {
      case .notDetermined:
        self.locationManager.requestWhenInUseAuthorization()
      case .authorizedWhenInUse, .authorizedAlways:
        self.locationManager.startUpdatingLocation()
      default:
        break
      }
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    let status = manager.authorizationStatus
    if status == .authorizedWhenInUse || status == .authorizedAlways {
      manager.startUpdatingLocation()
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    if let recent = locations.last {
      latestLocation = recent
    }
  }

  // MARK: - Pro Mode Native Manual Focus (MF) & Exposure (ISO / Shutter Speed)

  private func resolveCaptureDevice(cameraId: String) -> AVCaptureDevice? {
    if !cameraId.isEmpty, let device = AVCaptureDevice(uniqueID: cameraId) {
      return device
    }
    return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
      ?? AVCaptureDevice.default(for: .video)
  }

  private func getManualCapabilities(cameraId: String) -> [String: Any] {
    guard let device = resolveCaptureDevice(cameraId: cameraId) else {
      return [
        "supportsManualFocus": false,
        "supportsManualExposure": false,
      ]
    }

    let format = device.activeFormat
    let minIso = Double(format.minISO)
    let maxIso = Double(format.maxISO)
    let hwMinDur = CMTimeGetSeconds(format.minExposureDuration)
    let hwMaxDur = CMTimeGetSeconds(format.maxExposureDuration)
    let safeMinDur = (hwMinDur.isFinite && hwMinDur > 0) ? max(1.0 / 8000.0, hwMinDur) : (1.0 / 4000.0)
    let safeMaxDur = (hwMaxDur.isFinite && hwMaxDur > safeMinDur) ? min(1.0, hwMaxDur) : 1.0

    let curIso = Double(device.iso)
    let curDur = CMTimeGetSeconds(device.exposureDuration)
    let curLens = Double(device.lensPosition)

    var activeMaxW = 0
    var activeMaxH = 0
    var deviceMaxW = 0
    var deviceMaxH = 0
    if #available(iOS 16.0, *) {
      if let bestActive = format.supportedMaxPhotoDimensions.max(by: {
        Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height)
      }) {
        activeMaxW = Int(bestActive.width)
        activeMaxH = Int(bestActive.height)
      }
      for fmt in device.formats {
        if let best = fmt.supportedMaxPhotoDimensions.max(by: {
          Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height)
        }) {
          if Int64(best.width) * Int64(best.height) > Int64(deviceMaxW) * Int64(deviceMaxH) {
            deviceMaxW = Int(best.width)
            deviceMaxH = Int(best.height)
          }
        }
      }
    }

    return [
      "supportsManualFocus": device.isLockingFocusWithCustomLensPositionSupported,
      "supportsManualExposure": device.isExposureModeSupported(.custom),
      "minIso": minIso.isFinite ? minIso : 50.0,
      "maxIso": (maxIso.isFinite && maxIso > minIso) ? maxIso : 3200.0,
      "minExposureDurationSec": safeMinDur,
      "maxExposureDurationSec": safeMaxDur,
      "currentIso": curIso.isFinite ? max(minIso, min(maxIso, curIso)) : 100.0,
      "currentExposureDurationSec": curDur.isFinite ? max(safeMinDur, min(safeMaxDur, curDur)) : (1.0 / 125.0),
      "currentLensPosition": curLens.isFinite ? max(0.0, min(1.0, curLens)) : 0.5,
      "activeMaxPhotoWidth": activeMaxW,
      "activeMaxPhotoHeight": activeMaxH,
      "deviceMaxPhotoWidth": deviceMaxW,
      "deviceMaxPhotoHeight": deviceMaxH,
    ]
  }

  private func setManualFocus(cameraId: String, position: Double) -> Bool {
    guard let device = resolveCaptureDevice(cameraId: cameraId),
          device.isLockingFocusWithCustomLensPositionSupported else {
      return false
    }
    let clamped = Float(max(0.0, min(1.0, position)))
    do {
      try device.lockForConfiguration()
      device.setFocusModeLocked(lensPosition: clamped, completionHandler: nil)
      device.unlockForConfiguration()
      return true
    } catch {
      return false
    }
  }

  private func resetAutoFocus(cameraId: String) -> Bool {
    guard let device = resolveCaptureDevice(cameraId: cameraId),
          device.isFocusModeSupported(.continuousAutoFocus) else {
      return false
    }
    do {
      try device.lockForConfiguration()
      device.focusMode = .continuousAutoFocus
      device.unlockForConfiguration()
      return true
    } catch {
      return false
    }
  }

  private func setManualExposure(cameraId: String, iso: Double, durationSec: Double) -> Bool {
    guard let device = resolveCaptureDevice(cameraId: cameraId),
          device.isExposureModeSupported(.custom) else {
      return false
    }
    let format = device.activeFormat
    let clampedIso = Float(max(Double(format.minISO), min(Double(format.maxISO), iso)))
    let hwMinDur = CMTimeGetSeconds(format.minExposureDuration)
    let hwMaxDur = CMTimeGetSeconds(format.maxExposureDuration)
    let minDur = (hwMinDur.isFinite && hwMinDur > 0) ? hwMinDur : (1.0 / 8000.0)
    let maxDur = (hwMaxDur.isFinite && hwMaxDur > minDur) ? min(1.0, hwMaxDur) : 1.0
    let clampedDur = max(minDur, min(maxDur, durationSec))
    let time = CMTimeMakeWithSeconds(clampedDur, preferredTimescale: 1_000_000_000)

    do {
      try device.lockForConfiguration()
      device.setExposureModeCustom(duration: time, iso: clampedIso, completionHandler: nil)
      device.unlockForConfiguration()
      return true
    } catch {
      return false
    }
  }

  private func resetAutoExposure(cameraId: String) -> Bool {
    guard let device = resolveCaptureDevice(cameraId: cameraId),
          device.isExposureModeSupported(.continuousAutoExposure) else {
      return false
    }
    do {
      try device.lockForConfiguration()
      device.exposureMode = .continuousAutoExposure
      device.unlockForConfiguration()
      return true
    } catch {
      return false
    }
  }

  // MARK: - Full-Resolution GPU Analog Photo Renderer (CoreImage + Metal, 48MP-ready)

  private func renderVintagePhoto(
    sourcePath: String,
    outputPath: String,
    args: [String: Any],
    result: @escaping FlutterResult
  ) {
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      guard let self = self else { return }
      autoreleasepool {
        let sourceURL = URL(fileURLWithPath: sourcePath)
        let outputURL = URL(fileURLWithPath: outputPath)
        try? FileManager.default.removeItem(at: outputURL)

        guard var rawImage = CIImage(contentsOf: sourceURL, options: [.applyOrientationProperty: true]) else {
          DispatchQueue.main.async {
            result(FlutterError(code: "DECODE_FAILED", message: "Cannot load source photo", details: nil))
          }
          return
        }

        // When preview capture is locked at portraitUp (so only UI chrome rotates),
        // rotate saved photos upright using the real physical sensor orientation.
        let applyPhysicalOrientation = (args["applyPhysicalOrientation"] as? Bool) ?? false
        if applyPhysicalOrientation {
          let orient = self.cgOrientation(forDevice: self.lastPhysicalOrientation)
          if orient != .up {
            rawImage = rawImage.oriented(orient)
          }
        }

        let portraitAspectRatio = (args["portraitAspectRatio"] as? Double) ?? (2.0 / 3.0)
        let quality = max(0.5, min(1.0, (args["quality"] as? Double) ?? 0.95))
        let lutSize = (args["lutSize"] as? Int) ?? 17
        let lutTyped = args["lutData"] as? FlutterStandardTypedData
        let lutData = lutTyped?.data

        let softness = (args["softness"] as? Double) ?? 0.0
        let ortonGlowStrength = (args["ortonGlowStrength"] as? Double) ?? 0.0
        let clarityBoost = (args["clarityBoost"] as? Double) ?? 0.0
        let centerWeightedSharpness = (args["centerWeightedSharpness"] as? Bool) ?? false
        let smearyCornerStrength = (args["smearyCornerStrength"] as? Double) ?? 0.0
        let holgaSweetSpotOptics = (args["holgaSweetSpotOptics"] as? Bool) ?? false
        let chromaticAberration = (args["chromaticAberration"] as? Double) ?? 0.0
        let barrelDistortion = (args["barrelDistortion"] as? Double) ?? 0.0
        let halationStrength = (args["halationStrength"] as? Double) ?? 0.0
        let halationColorValue = (args["halationColorValue"] as? Int) ?? 0xFFFF3A1A
        let sicFlareStrength = (args["sicFlareStrength"] as? Double) ?? 0.0
        let directFlashStrength = (args["directFlashStrength"] as? Double) ?? 0.0
        let vignetteIntensity = (args["vignetteIntensity"] as? Double) ?? 0.0
        let tunnelVignette = (args["tunnelVignette"] as? Bool) ?? false
        let lightLeakIntensity = (args["lightLeakIntensity"] as? Double) ?? 0.0
        let verticalDoorLightLeak = (args["verticalDoorLightLeak"] as? Bool) ?? false
        let curvedBarrelLightLeak = (args["curvedBarrelLightLeak"] as? Bool) ?? false
        let polaroidChemistryArtifacts = (args["polaroidChemistryArtifacts"] as? Bool) ?? false
        let grainIntensity = (args["grainIntensity"] as? Double) ?? 0.0
        let shadowTintValue = (args["shadowTintValue"] as? Int) ?? 0xFF1F1B16
        let shadowLift = (args["shadowLift"] as? Double) ?? 0.0
        let showDateStamp = (args["showDateStamp"] as? Bool) ?? false
        let dateStampText = (args["dateStampText"] as? String) ?? ""
        let dateStampColorValue = (args["dateStampColorValue"] as? Int) ?? 0xFFFF5A1F
        let roughFilmMaskBorder = (args["roughFilmMaskBorder"] as? Bool) ?? false
        let hasPolaroidFrame = (args["hasPolaroidFrame"] as? Bool) ?? false
        let apertureFNumber = (args["apertureFNumber"] as? Double) ?? 2.8
        let focalLengthMm = (args["focalLengthMm"] as? Double) ?? 35.0
        let bokehStyle = (args["bokehStyle"] as? String) ?? "smooth"
        let disableApertureBokeh = (args["disableApertureBokeh"] as? Bool) ?? false
        let depthPath = args["depthPath"] as? String
        let focusPointX = args["focusPointX"] as? Double
        let focusPointY = args["focusPointY"] as? Double
        let leakSeedMillis = (args["capturedAtMillis"] as? Int64) ?? Int64(Date().timeIntervalSince1970 * 1000)

        // 0. Center-crop to target camera aspect ratio at full native sensor resolution (no downscale!).
        let srcExt = rawImage.extent
        let isPortrait = srcExt.height >= srcExt.width
        let targetRatio = CGFloat(isPortrait ? portraitAspectRatio : (1.0 / portraitAspectRatio))
        let srcRatio = srcExt.width / max(1.0, srcExt.height)
        var cropRect = srcExt
        if abs(srcRatio - targetRatio) >= 0.01 {
          if srcRatio > targetRatio {
            let newW = (srcExt.height * targetRatio).rounded()
            cropRect = CGRect(
              x: srcExt.midX - newW * 0.5,
              y: srcExt.minY,
              width: newW,
              height: srcExt.height
            )
          } else {
            let newH = (srcExt.width / targetRatio).rounded()
            cropRect = CGRect(
              x: srcExt.minX,
              y: srcExt.midY - newH * 0.5,
              width: srcExt.width,
              height: newH
            )
          }
        }

        let outW = max(2.0, cropRect.width.rounded())
        let outH = max(2.0, cropRect.height.rounded())
        let outRect = CGRect(x: 0, y: 0, width: outW, height: outH)
        let scaleRef = max(1.0, min(outW, outH) / 1920.0)
        let center = CIVector(x: outW * 0.5, y: outH * 0.5)
        let halfDiag = hypot(outW, outH) * 0.5

        var image = rawImage
          .cropped(to: cropRect)
          .transformed(by: CGAffineTransform(translationX: -cropRect.minX, y: -cropRect.minY))
          .cropped(to: outRect)

        func radialMask(innerR: CGFloat, outerR: CGFloat, innerWhite: Bool) -> CIImage? {
          guard let grad = CIFilter(name: "CIRadialGradient") else { return nil }
          grad.setValue(center, forKey: "inputCenter")
          grad.setValue(innerR, forKey: "inputRadius0")
          grad.setValue(outerR, forKey: "inputRadius1")
          grad.setValue(innerWhite ? CIColor.white : CIColor.black, forKey: "inputColor0")
          grad.setValue(innerWhite ? CIColor.black : CIColor.white, forKey: "inputColor1")
          return grad.outputImage?.cropped(to: outRect)
        }

        func applyUnsharp(_ input: CIImage, radius: Double, intensity: Double) -> CIImage {
          guard let f = CIFilter(name: "CIUnsharpMask") else { return input }
          f.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
          f.setValue(radius, forKey: kCIInputRadiusKey)
          f.setValue(intensity, forKey: kCIInputIntensityKey)
          return f.outputImage?.cropped(to: outRect) ?? input
        }

        func applyBlur(_ input: CIImage, radius: Double) -> CIImage {
          guard let f = CIFilter(name: "CIGaussianBlur") else { return input }
          f.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
          f.setValue(radius, forKey: kCIInputRadiusKey)
          return f.outputImage?.cropped(to: outRect) ?? input
        }

        func blendWithMask(fg: CIImage, bg: CIImage, mask: CIImage?) -> CIImage {
          guard let m = mask, let f = CIFilter(name: "CIBlendWithMask") else { return bg }
          f.setValue(fg, forKey: kCIInputImageKey)
          f.setValue(bg, forKey: kCIInputBackgroundImageKey)
          f.setValue(m, forKey: kCIInputMaskImageKey)
          return f.outputImage?.cropped(to: outRect) ?? bg
        }

        // Optical Aperture + Focal Length Depth-of-Field / Bokeh simulation driven by entrance pupil (f / N).
        // When Manual Focus (MF) is active (`disableApertureBokeh == true`), real phone lens focus overrides
        // simulated bokeh & aperture DOF completely.
        // Normalized to 50mm f/1.4 (35.7mm) with a gentle perceptual curve so wide lenses stay restrained
        // and telephoto lenses compress naturally. Holga (f/8), QuickSnap (f/10), and Polaroid (f/11) keep deep focus.
        let entrancePupilMm = max(1.0, focalLengthMm) / max(1.0, apertureFNumber)
        let refPupilMm = 50.0 / 1.4
        let bokehStrength = (disableApertureBokeh || apertureFNumber >= 7.5)
          ? 0.0
          : min(1.35, max(0.0, pow(entrancePupilMm / refPupilMm, 0.85)))
        if bokehStrength >= 0.08,
           let depthPath = depthPath,
           !depthPath.isEmpty,
           let depthBokeh = self.renderDepthMapBokeh(
             image: image,
             depthPath: depthPath,
             sourceExtent: srcExt,
             cropRect: cropRect,
             outRect: outRect,
             scaleRef: scaleRef,
             bokehStrength: bokehStrength,
             bokehStyle: bokehStyle,
             focusX: focusPointX,
             focusY: focusPointY
           ) {
          image = depthBokeh
        } else if bokehStrength >= 0.08,
           let masks = self.generateForegroundMask(
             sourceURL: sourceURL,
             sourceExtent: srcExt,
             cropRect: cropRect,
             outRect: outRect,
             featherRadius: max(0.8, (0.9 + bokehStrength * 0.55) * Double(scaleRef))
           ) {
          // Use 0.5x buffer (4x more detail than 0.25x) with background-only normalized blur
          // so bright shirts, skin, and dark hair NEVER bleed glowing halos into the background.
          let downScale: CGFloat = 0.5
          let smallW = max(96.0, (outW * downScale).rounded())
          let smallH = max(96.0, (outH * downScale).rounded())
          let smallRect = CGRect(x: 0, y: 0, width: smallW, height: smallH)
          let sx = self.smallScaleX(smallW, outW)
          let sy = self.smallScaleX(smallH, outH)

          let smallImage = image
            .clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .cropped(to: smallRect)
          let smallRawMask = masks.raw
            .clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .cropped(to: smallRect)

          // Build eroded background-only mask (foreground pixels become transparent 0,0,0,0).
          var bgMask: CIImage = smallRawMask
          if let inv = CIFilter(name: "CIColorInvert") {
            inv.setValue(smallRawMask, forKey: kCIInputImageKey)
            bgMask = inv.outputImage?.cropped(to: smallRect) ?? smallRawMask
          }
          if let tighten = CIFilter(name: "CIColorMatrix") {
            tighten.setValue(bgMask, forKey: kCIInputImageKey)
            tighten.setValue(CIVector(x: 1.19, y: 0, z: 0, w: 0), forKey: "inputRVector")
            tighten.setValue(CIVector(x: 0, y: 1.19, z: 0, w: 0), forKey: "inputGVector")
            tighten.setValue(CIVector(x: 0, y: 0, z: 1.19, w: 0), forKey: "inputBVector")
            tighten.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            tighten.setValue(CIVector(x: -0.19, y: -0.19, z: -0.19, w: 0), forKey: "inputBiasVector")
            bgMask = tighten.outputImage?.cropped(to: smallRect) ?? bgMask
          }
          if let clamp = CIFilter(name: "CIColorClamp") {
            clamp.setValue(bgMask, forKey: kCIInputImageKey)
            clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputMinComponents")
            clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
            bgMask = clamp.outputImage?.cropped(to: smallRect) ?? bgMask
          }
          if let erode = CIFilter(name: "CIMorphologyMinimum") {
            erode.setValue(bgMask.clampedToExtent(), forKey: kCIInputImageKey)
            erode.setValue(max(1.0, 2.0 * Double(scaleRef) * Double(downScale)), forKey: kCIInputRadiusKey)
            bgMask = erode.outputImage?.cropped(to: smallRect) ?? bgMask
          }

          let clearImg = CIImage(color: .clear).cropped(to: smallRect)
          var bgOnly = smallImage
          if let maskOut = CIFilter(name: "CIBlendWithMask") {
            maskOut.setValue(smallImage, forKey: kCIInputImageKey)
            maskOut.setValue(clearImg, forKey: kCIInputBackgroundImageKey)
            maskOut.setValue(bgMask, forKey: kCIInputMaskImageKey)
            bgOnly = maskOut.outputImage?.cropped(to: smallRect) ?? smallImage
          }

          func normalizedBgBlur(radius r: Double, style: String) -> CIImage {
            func clean(_ img: CIImage?) -> CIImage? {
              guard let raw = img?.cropped(to: smallRect) else { return nil }
              return raw.unpremultiplyingAlpha().settingAlphaOne(in: smallRect)
            }
            var gaussOut: CIImage?
            if let gauss = CIFilter(name: "CIGaussianBlur") {
              gauss.setValue(bgOnly.clampedToExtent(), forKey: kCIInputImageKey)
              gauss.setValue(r, forKey: kCIInputRadiusKey)
              gaussOut = clean(gauss.outputImage)
            }
            if (style == "heptagonal" || style == "zeiss_disc"),
               let disc = CIFilter(name: "CIDiscBlur") {
              disc.setValue(bgOnly.clampedToExtent(), forKey: kCIInputImageKey)
              disc.setValue(r * 0.90, forKey: kCIInputRadiusKey)
              if let discOut = clean(disc.outputImage),
                 let gOut = gaussOut,
                 let mix = CIFilter(name: "CIColorMatrix") {
                let discAlpha: CGFloat = style == "heptagonal" ? 0.55 : 0.35
                mix.setValue(discOut, forKey: kCIInputImageKey)
                mix.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
                mix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
                mix.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
                mix.setValue(CIVector(x: 0, y: 0, z: 0, w: discAlpha), forKey: "inputAVector")
                return (mix.outputImage ?? discOut).composited(over: gOut).cropped(to: smallRect)
              }
            }
            return gaussOut ?? smallImage
          }

          // Optical vintage blur scale (22px at 50mm f/1.4 @1080p ref) rendered at 0.5x for silky depth.
          let smallRadius = max(1.2, bokehStrength * 22.0 * Double(scaleRef) * Double(downScale))
          let farBg = normalizedBgBlur(radius: smallRadius, style: bokehStyle)
          let nearBg = normalizedBgBlur(radius: max(0.9, smallRadius * 0.52), style: "smooth")

          // Tight optical depth roll-off hugging the subject edge (avoids muddy half-blurred desk objects).
          var bgSmall = farBg
          if let falloffBlur = CIFilter(name: "CIGaussianBlur"),
             let nearMix = CIFilter(name: "CIBlendWithMask") {
            falloffBlur.setValue(smallRawMask.clampedToExtent(), forKey: kCIInputImageKey)
            falloffBlur.setValue(max(4.0, smallRadius * 0.65), forKey: kCIInputRadiusKey)
            let ringMask = falloffBlur.outputImage?.cropped(to: smallRect) ?? smallRawMask
            nearMix.setValue(nearBg, forKey: kCIInputImageKey)
            nearMix.setValue(farBg, forKey: kCIInputBackgroundImageKey)
            nearMix.setValue(ringMask, forKey: kCIInputMaskImageKey)
            bgSmall = nearMix.outputImage?.cropped(to: smallRect) ?? farBg
          }

          let bgFull = bgSmall
            .clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: outW / smallW, y: outH / smallH))
            .cropped(to: outRect)
          image = blendWithMask(fg: image, bg: bgFull, mask: masks.feathered)
        }

        // Lens MTF profile aligned per lens spec across all 15 cameras (37 lenses):
        // - Holga 120N: sharp inner 30% sweet spot, strong dreamy blur 30% -> 92%
        // - Fujifilm QuickSnap: global plastic soft + outermost 30% smear (70% -> 100%)
        // - Lomo LC-A: sharp center + outermost 25% tunnel smear (75% -> 102%)
        // - Olympus mju-II: crisp center + outermost 20% smeary corners (80% -> 102%)
        // - Contax T2 Sonnar: crisp center + gentle corner falloff (72% -> 102%)
        // - Polaroid / VHS-C / Hi8 / Leica / EOS 300: proportional softness (no false oversharpening)
        // - Nikkor FM2n / Zeiss G2 / Sony VX1000: crisp edge-to-edge clarity boost
        if holgaSweetSpotOptics {
          let sharp = applyUnsharp(image, radius: 1.4 * Double(scaleRef), intensity: 0.24)
          let soft = applyBlur(image, radius: 6.0 * Double(scaleRef))
          let mask = radialMask(innerR: halfDiag * 0.30, outerR: halfDiag * 0.92, innerWhite: false)
          image = blendWithMask(fg: soft, bg: sharp, mask: mask)
        } else if softness > 0.04 && smearyCornerStrength > 0.01 {
          let softBase = applyBlur(image, radius: max(0.8, softness * 2.5 * Double(scaleRef)))
          let edgeBlur = applyBlur(softBase, radius: max(1.8, smearyCornerStrength * 4.8 * Double(scaleRef)))
          let mask = radialMask(innerR: halfDiag * 0.70, outerR: halfDiag * 1.00, innerWhite: false)
          image = blendWithMask(fg: edgeBlur, bg: softBase, mask: mask)
        } else if smearyCornerStrength > 0.01 {
          let isLomo = smearyCornerStrength >= 0.95
          let sharp = applyUnsharp(image, radius: 1.4 * Double(scaleRef), intensity: isLomo ? 0.30 : 0.34)
          let cornerBlur = applyBlur(image, radius: (isLomo ? 4.2 : 3.6) * Double(scaleRef))
          let mask = radialMask(innerR: halfDiag * (isLomo ? 0.75 : 0.80), outerR: halfDiag * 1.02, innerWhite: false)
          image = blendWithMask(fg: cornerBlur, bg: sharp, mask: mask)
        } else if centerWeightedSharpness {
          let sharp = applyUnsharp(image, radius: 1.3 * Double(scaleRef), intensity: 0.28)
          let softCorner = applyBlur(image, radius: 1.8 * Double(scaleRef))
          let mask = radialMask(innerR: halfDiag * 0.72, outerR: halfDiag * 1.02, innerWhite: false)
          image = blendWithMask(fg: softCorner, bg: sharp, mask: mask)
        } else if clarityBoost > 0.02 {
          image = applyUnsharp(image, radius: 1.4 * Double(scaleRef), intensity: min(0.85, clarityBoost * 2.2))
        } else if softness >= 0.45 {
          image = applyBlur(image, radius: max(1.0, softness * 2.6 * Double(scaleRef)))
        } else if softness >= 0.12 {
          let baseRadius = softness * 2.2 * Double(scaleRef)
          let softImg = applyBlur(image, radius: max(0.30, baseRadius))
          // Vintage lenses (EOS 300 kit, Leica Summilux, etc.) keep gentle outer falloff.
          let edgeSoft = applyBlur(softImg, radius: max(0.65, baseRadius * 1.45))
          let mask = radialMask(innerR: halfDiag * 0.76, outerR: halfDiag * 1.04, innerWhite: false)
          image = blendWithMask(fg: edgeSoft, bg: softImg, mask: mask)
        } else {
          image = applyUnsharp(image, radius: 1.2 * Double(scaleRef), intensity: 0.18)
        }

        // Orton / diffusion glow (Polaroid 600 plastic 116mm f/11)
        if ortonGlowStrength > 0.01,
           let screen = CIFilter(name: "CIScreenBlendMode"),
           let alphaMat = CIFilter(name: "CIColorMatrix") {
          let glow = applyBlur(image, radius: 14.0 * Double(scaleRef))
          alphaMat.setValue(glow, forKey: kCIInputImageKey)
          alphaMat.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
          alphaMat.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
          alphaMat.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
          alphaMat.setValue(CIVector(x: 0, y: 0, z: 0, w: min(0.32, ortonGlowStrength)), forKey: "inputAVector")
          if let attenuated = alphaMat.outputImage {
            screen.setValue(attenuated, forKey: kCIInputImageKey)
            screen.setValue(image, forKey: kCIInputBackgroundImageKey)
            image = screen.outputImage?.cropped(to: outRect) ?? image
          }
        }

        // STAGE 1: Optical Barrel Distortion & Radial Edge Chromatic Aberration
        if barrelDistortion > 0.002,
           let bump = CIFilter(name: "CIBumpDistortion") {
          bump.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
          bump.setValue(center, forKey: kCIInputCenterKey)
          bump.setValue(halfDiag * 1.12, forKey: kCIInputRadiusKey)
          bump.setValue(min(0.60, barrelDistortion * 1.8), forKey: kCIInputScaleKey)
          image = bump.outputImage?.cropped(to: outRect) ?? image
        }

        if chromaticAberration > 0.04,
           let rMat = CIFilter(name: "CIColorMatrix"),
           let gMat = CIFilter(name: "CIColorMatrix"),
           let bMat = CIFilter(name: "CIColorMatrix"),
           let max1 = CIFilter(name: "CIMaximumCompositing"),
           let max2 = CIFilter(name: "CIMaximumCompositing") {
          let frac = CGFloat(min(0.0055, chromaticAberration * 0.0022))
          func radialScale(_ s: CGFloat) -> CIImage {
            let t = CGAffineTransform(translationX: outW * 0.5, y: outH * 0.5)
              .scaledBy(x: s, y: s)
              .translatedBy(x: -outW * 0.5, y: -outH * 0.5)
            return image.clampedToExtent().transformed(by: t).cropped(to: outRect)
          }
          rMat.setValue(radialScale(1.0 + frac), forKey: kCIInputImageKey)
          rMat.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
          rMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputGVector")
          rMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBVector")
          rMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")

          gMat.setValue(image, forKey: kCIInputImageKey)
          gMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputRVector")
          gMat.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
          gMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBVector")
          gMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")

          bMat.setValue(radialScale(1.0 - frac), forKey: kCIInputImageKey)
          bMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputRVector")
          bMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputGVector")
          bMat.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
          bMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")

          if let rImg = rMat.outputImage, let gImg = gMat.outputImage, let bImg = bMat.outputImage {
            max1.setValue(rImg, forKey: kCIInputImageKey)
            max1.setValue(gImg, forKey: kCIInputBackgroundImageKey)
            if let rg = max1.outputImage {
              max2.setValue(bImg, forKey: kCIInputImageKey)
              max2.setValue(rg, forKey: kCIInputBackgroundImageKey)
              if let caImg = max2.outputImage?.cropped(to: outRect) {
                let edgeMask = radialMask(innerR: halfDiag * 0.42, outerR: halfDiag * 0.98, innerWhite: false)
                image = blendWithMask(fg: caImg, bg: image, mask: edgeMask)
              }
            }
          }
        }

        // STAGE 2: Specular Highlight Halation & Nikon SIC Ghost Flare
        if (halationStrength > 0.04 || sicFlareStrength > 0.04),
           let hiExtract = CIFilter(name: "CIColorMatrix") {
          hiExtract.setValue(image, forKey: kCIInputImageKey)
          hiExtract.setValue(CIVector(x: 3.85, y: 0, z: 0, w: 0), forKey: "inputRVector")
          hiExtract.setValue(CIVector(x: 0, y: 3.85, z: 0, w: 0), forKey: "inputGVector")
          hiExtract.setValue(CIVector(x: 0, y: 0, z: 3.85, w: 0), forKey: "inputBVector")
          hiExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
          hiExtract.setValue(CIVector(x: -2.85, y: -2.85, z: -2.85, w: 0), forKey: "inputBiasVector")

          if var brights = hiExtract.outputImage?.cropped(to: outRect) {
            if let clamp = CIFilter(name: "CIColorClamp") {
              clamp.setValue(brights, forKey: kCIInputImageKey)
              clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
              clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
              brights = clamp.outputImage?.cropped(to: outRect) ?? brights
            }
            let blurredHi = applyBlur(brights, radius: 18.0 * Double(scaleRef))
            if halationStrength > 0.04,
               let tint = CIFilter(name: "CIColorMatrix"),
               let screen = CIFilter(name: "CIScreenBlendMode") {
              let hr = CGFloat((halationColorValue >> 16) & 0xFF) / 255.0
              let hg = CGFloat((halationColorValue >> 8) & 0xFF) / 255.0
              let hb = CGFloat(halationColorValue & 0xFF) / 255.0
              tint.setValue(blurredHi, forKey: kCIInputImageKey)
              tint.setValue(CIVector(x: hr, y: 0, z: 0, w: 0), forKey: "inputRVector")
              tint.setValue(CIVector(x: 0, y: hg, z: 0, w: 0), forKey: "inputGVector")
              tint.setValue(CIVector(x: 0, y: 0, z: hb, w: 0), forKey: "inputBVector")
              tint.setValue(CIVector(x: 0, y: 0, z: 0, w: min(0.85, halationStrength * 0.92)), forKey: "inputAVector")
              if let haloLayer = tint.outputImage {
                screen.setValue(haloLayer, forKey: kCIInputImageKey)
                screen.setValue(image, forKey: kCIInputBackgroundImageKey)
                image = screen.outputImage?.cropped(to: outRect) ?? image
              }
            }
            if sicFlareStrength > 0.04,
               let tint = CIFilter(name: "CIColorMatrix"),
               let screen = CIFilter(name: "CIScreenBlendMode") {
              let flipped = blurredHi
                .transformed(by: CGAffineTransform(translationX: outW, y: outH).scaledBy(x: -1, y: -1))
                .cropped(to: outRect)
              tint.setValue(flipped, forKey: kCIInputImageKey)
              tint.setValue(CIVector(x: 0.25, y: 0, z: 0, w: 0), forKey: "inputRVector")
              tint.setValue(CIVector(x: 0, y: 0.72, z: 0, w: 0), forKey: "inputGVector")
              tint.setValue(CIVector(x: 0, y: 0, z: 0.62, w: 0), forKey: "inputBVector")
              tint.setValue(CIVector(x: 0, y: 0, z: 0, w: min(0.32, sicFlareStrength * 0.35)), forKey: "inputAVector")
              if let flareLayer = tint.outputImage {
                screen.setValue(flareLayer, forKey: kCIInputImageKey)
                screen.setValue(image, forKey: kCIInputBackgroundImageKey)
                image = screen.outputImage?.cropped(to: outRect) ?? image
              }
            }
          }
        }

        // STAGE 3: Exact Fused 17x17x17 3D Color Grading LUT (ColorMatrix + Selective HSL + Tone Curve + Split Toning)
        if let data = lutData,
           data.count == lutSize * lutSize * lutSize * 4 * MemoryLayout<Float>.size,
           let cubeFilter = CIFilter(name: "CIColorCubeWithColorSpace") {
          let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
          cubeFilter.setValue(lutSize, forKey: "inputCubeDimension")
          cubeFilter.setValue(data as NSData, forKey: "inputCubeData")
          cubeFilter.setValue(srgb, forKey: "inputColorSpace")
          cubeFilter.setValue(image, forKey: kCIInputImageKey)
          image = cubeFilter.outputImage?.cropped(to: outRect) ?? image
        }

        // STAGE 4: Direct Flash, Optical/Tunnel Vignette, Light Leaks, & Polaroid Artifacts
        if directFlashStrength > 0.01 {
          let isOverpowered = directFlashStrength > 0.85
          let isMudFlash = shadowLift >= 0.07
          let centerMask = radialMask(
            innerR: 0,
            outerR: halfDiag * (isOverpowered ? 0.56 : 0.62),
            innerWhite: true
          )
          if let boostMat = CIFilter(name: "CIColorMatrix") {
            let gain = 1.0 + directFlashStrength * (isOverpowered || isMudFlash ? 0.24 : 0.16)
            boostMat.setValue(image, forKey: kCIInputImageKey)
            boostMat.setValue(CIVector(x: gain, y: 0, z: 0, w: 0), forKey: "inputRVector")
            boostMat.setValue(CIVector(x: 0, y: gain, z: 0, w: 0), forKey: "inputGVector")
            boostMat.setValue(CIVector(x: 0, y: 0, z: gain, w: 0), forKey: "inputBVector")
            boostMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            if let boosted = boostMat.outputImage?.cropped(to: outRect) {
              image = blendWithMask(fg: boosted, bg: image, mask: centerMask)
            }
          }
          let edgeMask = radialMask(
            innerR: halfDiag * (isOverpowered ? 0.34 : 0.40),
            outerR: halfDiag * 1.05,
            innerWhite: false
          )
          let dropGain = max(0.22, 1.0 - directFlashStrength * (isOverpowered ? 0.72 : 0.52))
          if let dropMat = CIFilter(name: "CIColorMatrix") {
            dropMat.setValue(image, forKey: kCIInputImageKey)
            dropMat.setValue(CIVector(x: dropGain, y: 0, z: 0, w: 0), forKey: "inputRVector")
            dropMat.setValue(CIVector(x: 0, y: dropGain, z: 0, w: 0), forKey: "inputGVector")
            dropMat.setValue(CIVector(x: 0, y: 0, z: dropGain, w: 0), forKey: "inputBVector")
            dropMat.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            if let darkened = dropMat.outputImage?.cropped(to: outRect) {
              if isMudFlash {
                let sColor = self.ciColor(fromArgb: shadowTintValue, alphaOverride: min(0.45, directFlashStrength * 0.38))
                let mudBg = CIImage(color: sColor).cropped(to: outRect).composited(over: darkened)
                image = blendWithMask(fg: mudBg, bg: image, mask: edgeMask)
              } else {
                image = blendWithMask(fg: darkened, bg: image, mask: edgeMask)
              }
            }
          }
        }

        if vignetteIntensity > 0.01 {
          let edgeMult = tunnelVignette ? (holgaSweetSpotOptics ? 1.44 : 1.36) : 0.88
          let edgeAlpha = min(0.95, vignetteIntensity * edgeMult)
          let innerFrac: CGFloat = tunnelVignette ? 0.22 : 0.30
          let outerFrac: CGFloat = tunnelVignette ? (holgaSweetSpotOptics ? 0.90 : 0.96) : 1.08
          if let grad = CIFilter(name: "CIRadialGradient") {
            grad.setValue(center, forKey: "inputCenter")
            grad.setValue(halfDiag * innerFrac, forKey: "inputRadius0")
            grad.setValue(halfDiag * outerFrac, forKey: "inputRadius1")
            grad.setValue(CIColor(red: 0, green: 0, blue: 0, alpha: 0), forKey: "inputColor0")
            grad.setValue(CIColor(red: 0, green: 0, blue: 0, alpha: edgeAlpha), forKey: "inputColor1")
            if let vig = grad.outputImage?.cropped(to: outRect) {
              image = vig.composited(over: image).cropped(to: outRect)
            }
          }
        }

        if lightLeakIntensity > 0.01,
           let leakOverlay = self.makePhotoLightLeakOverlay(
             targetSize: outRect.size,
             intensity: lightLeakIntensity,
             verticalDoor: verticalDoorLightLeak,
             curvedBarrel: curvedBarrelLightLeak,
             seedMillis: leakSeedMillis
           ),
           let screen = CIFilter(name: "CIScreenBlendMode") {
          screen.setValue(leakOverlay, forKey: kCIInputImageKey)
          screen.setValue(image, forKey: kCIInputBackgroundImageKey)
          image = screen.outputImage?.cropped(to: outRect) ?? image
        }

        if polaroidChemistryArtifacts,
           let hazeOverlay = self.makePolaroidHazeOverlay(targetSize: outRect.size) {
          image = hazeOverlay.composited(over: image).cropped(to: outRect)
        }

        // STAGE 5: Monochromatic Organic Film Grain (scaled proportionally for 12MP–48MP)
        if grainIntensity > 0.01,
           let noiseGen = CIFilter(name: "CIRandomGenerator")?.outputImage,
           let monoGrain = CIFilter(name: "CIColorMatrix"),
           let softLight = CIFilter(name: "CISoftLightBlendMode") {
          let grainScale = max(1.0, min(outW, outH) / 1440.0)
          let seedX = CGFloat((leakSeedMillis % 997) + 13)
          let seedY = CGFloat(((leakSeedMillis / 7) % 991) + 29)
          let scaledNoise = noiseGen
            .transformed(by: CGAffineTransform(translationX: seedX, y: seedY).scaledBy(x: grainScale, y: grainScale))
            .cropped(to: outRect)
          monoGrain.setValue(scaledNoise, forKey: kCIInputImageKey)
          monoGrain.setValue(CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), forKey: "inputRVector")
          monoGrain.setValue(CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), forKey: "inputGVector")
          monoGrain.setValue(CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), forKey: "inputBVector")
          monoGrain.setValue(CIVector(x: 0, y: 0, z: 0, w: min(0.28, grainIntensity * 0.44)), forKey: "inputAVector")
          if let grainLayer = monoGrain.outputImage {
            softLight.setValue(grainLayer, forKey: kCIInputImageKey)
            softLight.setValue(image, forKey: kCIInputBackgroundImageKey)
            image = softLight.outputImage?.cropped(to: outRect) ?? image
          }
        }

        // STAGE 6: Retro Quartz Date Stamp, Holga 6x6 Film Gate Mask, & Polaroid 600 Paper Frame
        if showDateStamp && !dateStampText.isEmpty,
           let stampOverlay = self.makePhotoDateStampOverlay(
             targetSize: outRect.size,
             text: dateStampText,
             colorValue: dateStampColorValue
           ) {
          image = stampOverlay.composited(over: image).cropped(to: outRect)
        }

        if roughFilmMaskBorder,
           let maskBorder = self.makeHolgaRoughBorderOverlay(targetSize: outRect.size) {
          image = maskBorder.composited(over: image).cropped(to: outRect)
        }

        var finalImage = image
        if hasPolaroidFrame {
          let sideBorder = max(14.0, (outW * 0.057).rounded())
          let topBorder = sideBorder
          let bottomBorder = max(54.0, (outW * 0.297).rounded())
          let canvasW = outW + sideBorder * 2.0
          let canvasH = outH + topBorder + bottomBorder
          let canvasRect = CGRect(x: 0, y: 0, width: canvasW, height: canvasH)
          let paper = CIImage(color: CIColor(red: 0.965, green: 0.961, blue: 0.941, alpha: 1.0))
            .cropped(to: canvasRect)
          let innerShadowRect = CGRect(
            x: sideBorder - 2.0,
            y: bottomBorder - 2.0,
            width: outW + 4.0,
            height: outH + 4.0
          )
          let innerShadow = CIImage(color: CIColor(red: 0.847, green: 0.835, blue: 0.804, alpha: 1.0))
            .cropped(to: innerShadowRect)
          let placed = image
            .transformed(by: CGAffineTransform(translationX: sideBorder, y: bottomBorder))
          finalImage = placed
            .composited(over: innerShadow)
            .composited(over: paper)
            .cropped(to: canvasRect)
        }

        let finalExt = finalImage.extent
        let outCs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        do {
          try self.photoGpuContext.writeJPEGRepresentation(
            of: finalImage,
            to: outputURL,
            colorSpace: outCs,
            options: [
              CIImageRepresentationOption(
                rawValue: kCGImageDestinationLossyCompressionQuality as String
              ): quality,
            ]
          )
          DispatchQueue.main.async {
            result([
              "outputPath": outputPath,
              "width": Int(finalExt.width.rounded()),
              "height": Int(finalExt.height.rounded()),
            ])
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "ENCODE_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }

  private func smallScaleX(_ small: CGFloat, _ full: CGFloat) -> CGFloat {
    return small / max(1.0, full)
  }

  /// Renders physically progressive, zero-halo 3-tier bokeh driven by real hardware
  /// `AVDepthData` (`DisparityFloat32`, larger value = closer to camera).
  private func renderDepthMapBokeh(
    image: CIImage,
    depthPath: String,
    sourceExtent: CGRect,
    cropRect: CGRect,
    outRect: CGRect,
    scaleRef: CGFloat,
    bokehStrength: Double,
    bokehStyle: String,
    focusX: Double?,
    focusY: Double?
  ) -> CIImage? {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: depthPath)),
          data.count >= 8 else {
      return nil
    }
    let header = data.withUnsafeBytes { ptr -> (Int, Int) in
      let w = Int(ptr.load(fromByteOffset: 0, as: UInt32.self))
      let h = Int(ptr.load(fromByteOffset: 4, as: UInt32.self))
      return (w, h)
    }
    let dw = header.0
    let dh = header.1
    guard dw >= 16, dh >= 16, data.count >= 8 + dw * dh * 4 else {
      return nil
    }

    var disp = [Float](repeating: 0, count: dw * dh)
    data.withUnsafeBytes { raw in
      let floats = raw.baseAddress!.advanced(by: 8).assumingMemoryBound(to: Float.self)
      for i in 0..<(dw * dh) {
        let v = floats[i]
        disp[i] = v.isFinite ? v : 0
      }
    }

    // Crop the depth grid identically to the photo's aspect-ratio crop.
    // Note: in CIImage extent y=0 is bottom, while bitmapData row 0 is top.
    let normX = Double((cropRect.minX - sourceExtent.minX) / max(1.0, sourceExtent.width))
    let normW = Double(cropRect.width / max(1.0, sourceExtent.width))
    let normH = Double(cropRect.height / max(1.0, sourceExtent.height))
    let normTop = Double((sourceExtent.maxY - cropRect.maxY) / max(1.0, sourceExtent.height))

    let x0 = max(0, min(dw - 1, Int((normX * Double(dw)).rounded(.down))))
    let y0 = max(0, min(dh - 1, Int((normTop * Double(dh)).rounded(.down))))
    let cw = max(8, min(dw - x0, Int((normW * Double(dw)).rounded())))
    let ch = max(8, min(dh - y0, Int((normH * Double(dh)).rounded())))

    var cropped = [Float](repeating: 0, count: cw * ch)
    for y in 0..<ch {
      let srcRow = (y0 + y) * dw + x0
      let dstRow = y * cw
      for x in 0..<cw {
        cropped[dstRow + x] = disp[srcRow + x]
      }
    }

    // Determine exact focus disparity from tapped point (or closest salient subject in central region).
    var focusDisp: Float = 0
    if let fx = focusX, let fy = focusY {
      let px = max(0, min(cw - 1, Int(fx * Double(cw))))
      let py = max(0, min(ch - 1, Int(fy * Double(ch))))
      let halfW = max(2, Int(Double(cw) * 0.03))
      let halfH = max(2, Int(Double(ch) * 0.03))
      var samples: [Float] = []
      for y in max(0, py - halfH)...min(ch - 1, py + halfH) {
        for x in max(0, px - halfW)...min(cw - 1, px + halfW) {
          let v = cropped[y * cw + x]
          if v > 0.01 { samples.append(v) }
        }
      }
      if !samples.isEmpty {
        samples.sort()
        focusDisp = samples[samples.count / 2]
      }
    }
    if focusDisp <= 0.01 {
      var samples: [Float] = []
      let sx0 = Int(Double(cw) * 0.25)
      let sx1 = Int(Double(cw) * 0.75)
      let sy0 = Int(Double(ch) * 0.20)
      let sy1 = Int(Double(ch) * 0.80)
      for y in stride(from: sy0, to: sy1, by: 2) {
        for x in stride(from: sx0, to: sx1, by: 2) {
          let v = cropped[y * cw + x]
          if v > 0.01 { samples.append(v) }
        }
      }
      guard !samples.isEmpty else { return nil }
      samples.sort()
      // 75th percentile locks cleanly onto the close foreground portrait subject.
      focusDisp = samples[min(samples.count - 1, Int(Double(samples.count) * 0.75))]
    }

    // Fill invalid/missing LiDAR/stereo disparity holes (0 / NaN on dark hair, glass, etc.)
    // from nearest valid neighbor so foreground edges don't get punched into max blur.
    var filled = cropped
    for y in 0..<ch {
      let row = y * cw
      var lastValid: Float = 0
      for x in 0..<cw {
        let v = filled[row + x]
        if v > 0.005 {
          lastValid = v
        } else if lastValid > 0.005 {
          filled[row + x] = lastValid
        }
      }
      lastValid = 0
      for x in stride(from: cw - 1, through: 0, by: -1) {
        let v = filled[row + x]
        if v > 0.005 {
          lastValid = v
        } else if lastValid > 0.005 {
          filled[row + x] = lastValid
        }
      }
    }
    for x in 0..<cw {
      var lastValid: Float = 0
      for y in 0..<ch {
        let idx = y * cw + x
        let v = filled[idx]
        if v > 0.005 {
          lastValid = v
        } else if lastValid > 0.005 {
          filled[idx] = lastValid
        }
      }
      lastValid = 0
      for y in stride(from: ch - 1, through: 0, by: -1) {
        let idx = y * cw + x
        let v = filled[idx]
        if v > 0.005 {
          lastValid = v
        } else if lastValid > 0.005 {
          filled[idx] = lastValid
        }
      }
    }

    // Build per-pixel Circle-of-Confusion (0 = sharp, 1 = deep background bokeh) from real disparity.
    let dofSlab = Float(0.14 / max(0.35, bokehStrength))
    let maxSpread: Float = 0.82
    var cocBytes = [UInt8](repeating: 0, count: cw * ch)
    for i in 0..<(cw * ch) {
      let d = filled[i]
      if d <= 0.005 {
        cocBytes[i] = 0
        continue
      }
      let diff = abs(d - focusDisp)
      let t = max(0.0, min(1.0, (diff - dofSlab) / maxSpread))
      let smooth = t * t * (3.0 - 2.0 * t)
      cocBytes[i] = UInt8(max(0, min(255, Int((smooth * 255.0).rounded()))))
    }

    let cocData = Data(cocBytes)
    let rawCocCI = CIImage(
      bitmapData: cocData,
      bytesPerRow: cw,
      size: CGSize(width: cw, height: ch),
      format: .R8,
      colorSpace: nil
    )

    let outW = outRect.width
    let outH = outRect.height
    let downScale: CGFloat = 0.5
    let smallW = max(96.0, (outW * downScale).rounded())
    let smallH = max(96.0, (outH * downScale).rounded())
    let smallRect = CGRect(x: 0, y: 0, width: smallW, height: smallH)
    let sx = smallScaleX(smallW, outW)
    let sy = smallScaleX(smallH, outH)

    let smallImage = image
      .clampedToExtent()
      .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
      .cropped(to: smallRect)

    // Smoothly upscale CoC map to both 0.5x (for zero-halo masking) and full resolution (for blending).
    let cocSmall = rawCocCI
      .clampedToExtent()
      .transformed(by: CGAffineTransform(scaleX: smallW / CGFloat(cw), y: smallH / CGFloat(ch)))
      .cropped(to: smallRect)
      .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1.2, 2.0 * Double(scaleRef) * Double(downScale))])
      .cropped(to: smallRect)

    func cocAlphaMask(start: Double, width: Double, source: CIImage, rect: CGRect) -> CIImage {
      let invW = 1.0 / max(0.05, width)
      let bias = -start * invW
      var m = source
      if let mat = CIFilter(name: "CIColorMatrix") {
        mat.setValue(source, forKey: kCIInputImageKey)
        mat.setValue(CIVector(x: invW, y: 0, z: 0, w: 0), forKey: "inputRVector")
        mat.setValue(CIVector(x: invW, y: 0, z: 0, w: 0), forKey: "inputGVector")
        mat.setValue(CIVector(x: invW, y: 0, z: 0, w: 0), forKey: "inputBVector")
        mat.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        mat.setValue(CIVector(x: bias, y: bias, z: bias, w: 0), forKey: "inputBiasVector")
        m = mat.outputImage?.cropped(to: rect) ?? source
      }
      if let clamp = CIFilter(name: "CIColorClamp") {
        clamp.setValue(m, forKey: kCIInputImageKey)
        clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputMinComponents")
        clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
        m = clamp.outputImage?.cropped(to: rect) ?? m
      }
      return m
    }

    let clearImg = CIImage(color: .clear).cropped(to: smallRect)
    func zeroHaloLayer(minCoc: Double, radius: Double, useDiscStyle: Bool) -> CIImage {
      var bgWeight = cocAlphaMask(start: minCoc, width: 0.14, source: cocSmall, rect: smallRect)
      if let erode = CIFilter(name: "CIMorphologyMinimum") {
        erode.setValue(bgWeight.clampedToExtent(), forKey: kCIInputImageKey)
        erode.setValue(max(1.0, 1.5 * Double(scaleRef) * Double(downScale)), forKey: kCIInputRadiusKey)
        bgWeight = erode.outputImage?.cropped(to: smallRect) ?? bgWeight
      }
      var masked = smallImage
      if let cut = CIFilter(name: "CIBlendWithMask") {
        cut.setValue(smallImage, forKey: kCIInputImageKey)
        cut.setValue(clearImg, forKey: kCIInputBackgroundImageKey)
        cut.setValue(bgWeight, forKey: kCIInputMaskImageKey)
        masked = cut.outputImage?.cropped(to: smallRect) ?? smallImage
      }
      func clean(_ img: CIImage?) -> CIImage? {
        guard let raw = img?.cropped(to: smallRect) else { return nil }
        return raw.unpremultiplyingAlpha().settingAlphaOne(in: smallRect)
      }
      var gaussOut: CIImage?
      if let g = CIFilter(name: "CIGaussianBlur") {
        g.setValue(masked.clampedToExtent(), forKey: kCIInputImageKey)
        g.setValue(radius, forKey: kCIInputRadiusKey)
        gaussOut = clean(g.outputImage)
      }
      if useDiscStyle, (bokehStyle == "heptagonal" || bokehStyle == "zeiss_disc"),
         let disc = CIFilter(name: "CIDiscBlur") {
        disc.setValue(masked.clampedToExtent(), forKey: kCIInputImageKey)
        disc.setValue(radius * 0.90, forKey: kCIInputRadiusKey)
        if let dOut = clean(disc.outputImage),
           let gOut = gaussOut,
           let mix = CIFilter(name: "CIColorMatrix") {
          let discAlpha: CGFloat = bokehStyle == "heptagonal" ? 0.55 : 0.35
          mix.setValue(dOut, forKey: kCIInputImageKey)
          mix.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
          mix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
          mix.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
          mix.setValue(CIVector(x: 0, y: 0, z: 0, w: discAlpha), forKey: "inputAVector")
          return (mix.outputImage ?? dOut).composited(over: gOut).cropped(to: smallRect)
        }
      }
      return gaussOut ?? smallImage
    }

    // 3 progressive depth tiers: near (0.42x), mid (0.72x), far (1.0x) matching 22px @50mm f/1.4.
    let farRadius = max(1.4, bokehStrength * 22.0 * Double(scaleRef) * Double(downScale))
    let nearLayer = zeroHaloLayer(minCoc: 0.08, radius: max(1.0, farRadius * 0.42), useDiscStyle: false)
    let midLayer = zeroHaloLayer(minCoc: 0.28, radius: max(1.2, farRadius * 0.72), useDiscStyle: false)
    let farLayer = zeroHaloLayer(minCoc: 0.52, radius: farRadius, useDiscStyle: true)

    func upscale(_ img: CIImage) -> CIImage {
      img
        .clampedToExtent()
        .transformed(by: CGAffineTransform(scaleX: outW / smallW, y: outH / smallH))
        .cropped(to: outRect)
    }

    let cocFull = rawCocCI
      .clampedToExtent()
      .transformed(by: CGAffineTransform(scaleX: outW / CGFloat(cw), y: outH / CGFloat(ch)))
      .cropped(to: outRect)
      .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1.0, 1.4 * Double(scaleRef))])
      .cropped(to: outRect)

    func blend(fg: CIImage, bg: CIImage, mask: CIImage) -> CIImage {
      guard let f = CIFilter(name: "CIBlendWithMask") else { return bg }
      f.setValue(fg, forKey: kCIInputImageKey)
      f.setValue(bg, forKey: kCIInputBackgroundImageKey)
      f.setValue(mask, forKey: kCIInputMaskImageKey)
      return f.outputImage?.cropped(to: outRect) ?? bg
    }

    var out = image
    out = blend(fg: upscale(nearLayer), bg: out, mask: cocAlphaMask(start: 0.06, width: 0.30, source: cocFull, rect: outRect))
    out = blend(fg: upscale(midLayer), bg: out, mask: cocAlphaMask(start: 0.30, width: 0.32, source: cocFull, rect: outRect))
    out = blend(fg: upscale(farLayer), bg: out, mask: cocAlphaMask(start: 0.56, width: 0.34, source: cocFull, rect: outRect))
    return out
  }

  private func maskCoverageRatio(_ buffer: CVPixelBuffer) -> Double? {
    let testCI = CIImage(cvPixelBuffer: buffer)
    guard let avg = CIFilter(name: "CIAreaAverage") else { return nil }
    avg.setValue(testCI, forKey: kCIInputImageKey)
    avg.setValue(CIVector(cgRect: testCI.extent), forKey: kCIInputExtentKey)
    guard let out = avg.outputImage else { return nil }
    var px = [UInt8](repeating: 0, count: 4)
    photoGpuContext.render(
      out,
      toBitmap: &px,
      rowBytes: 4,
      bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
      format: .RGBA8,
      colorSpace: CGColorSpaceCreateDeviceRGB()
    )
    return Double(px[0]) / 255.0
  }

  private func maskHasUsableCoverage(_ buffer: CVPixelBuffer) -> Bool {
    guard let fgRatio = maskCoverageRatio(buffer) else { return true }
    return fgRatio >= 0.03 && fgRatio <= 0.94
  }

  /// Extracts a high-detail foreground subject matte on the Apple Neural Engine.
  /// Prefers iOS 17+ `VNGenerateForegroundInstanceMaskRequest` (depth + saliency aware so distant
  /// background people drop out and adjacent desk objects are not sliced in half), falling back
  /// to `VNGeneratePersonSegmentationRequest` (.accurate) on older iOS or empty saliency results.
  private func generateForegroundMask(
    sourceURL: URL,
    sourceExtent: CGRect,
    cropRect: CGRect,
    outRect: CGRect,
    featherRadius: Double
  ) -> (feathered: CIImage, raw: CIImage)? {
    guard let imgSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else {
      return nil
    }
    let thumbOpts: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: 1024,
    ]
    guard let proxy = CGImageSourceCreateThumbnailAtIndex(imgSource, 0, thumbOpts as CFDictionary) else {
      return nil
    }

    let handler = VNImageRequestHandler(cgImage: proxy, options: [:])
    var rawMaskBuffer: CVPixelBuffer?

    // 1. Prefer salient foreground instance mask (iOS 17+), filtering down to dominant subject(s)
    // so distant background people and tiny stray desk props get cleanly blurred.
    if #available(iOS 17.0, *) {
      let fgRequest = VNGenerateForegroundInstanceMaskRequest()
      do {
        try handler.perform([fgRequest])
        if let obs = fgRequest.results?.first, !obs.allInstances.isEmpty {
          var selectedInstances = obs.allInstances
          if obs.allInstances.count > 1 {
            var areas: [(Int, Double)] = []
            var maxArea = 0.0
            for idx in obs.allInstances {
              if let singleMask = try? obs.generateScaledMaskForImage(
                forInstances: IndexSet(integer: idx),
                from: handler
              ),
                 let ratio = self.maskCoverageRatio(singleMask) {
                areas.append((idx, ratio))
                if ratio > maxArea { maxArea = ratio }
              }
            }
            if maxArea > 0.03 {
              let threshold = max(0.03, maxArea * 0.45)
              var kept = IndexSet()
              for (idx, ratio) in areas where ratio >= threshold {
                kept.insert(idx)
              }
              if !kept.isEmpty {
                selectedInstances = kept
              }
            }
          }
          let candidate = try obs.generateScaledMaskForImage(
            forInstances: selectedInstances,
            from: handler
          )
          if self.maskHasUsableCoverage(candidate) {
            rawMaskBuffer = candidate
          }
        }
      } catch {
        rawMaskBuffer = nil
      }
    }

    // 2. Fallback to accurate person segmentation on older iOS or empty saliency scenes.
    if rawMaskBuffer == nil {
      let personRequest = VNGeneratePersonSegmentationRequest()
      personRequest.qualityLevel = .accurate
      personRequest.outputPixelFormat = kCVPixelFormatType_OneComponent8
      do {
        try handler.perform([personRequest])
        if let candidate = personRequest.results?.first?.pixelBuffer,
           self.maskHasUsableCoverage(candidate) {
          rawMaskBuffer = candidate
        }
      } catch {
        rawMaskBuffer = nil
      }
    }

    guard let buffer = rawMaskBuffer else {
      return nil
    }

    let maskCI = CIImage(cvPixelBuffer: buffer)
    let mExt = maskCI.extent
    guard mExt.width > 1, mExt.height > 1 else {
      return nil
    }

    // Align the mask crop identically to the photo's aspect-ratio crop.
    let normX = (cropRect.minX - sourceExtent.minX) / max(1.0, sourceExtent.width)
    let normY = (cropRect.minY - sourceExtent.minY) / max(1.0, sourceExtent.height)
    let normW = cropRect.width / max(1.0, sourceExtent.width)
    let normH = cropRect.height / max(1.0, sourceExtent.height)

    let mCrop = CGRect(
      x: mExt.minX + normX * mExt.width,
      y: mExt.minY + normY * mExt.height,
      width: max(1.0, normW * mExt.width),
      height: max(1.0, normH * mExt.height)
    )

    let aligned = maskCI
      .cropped(to: mCrop)
      .transformed(by: CGAffineTransform(translationX: -mCrop.minX, y: -mCrop.minY))
      .transformed(by: CGAffineTransform(scaleX: outRect.width / mCrop.width, y: outRect.height / mCrop.height))
      .cropped(to: outRect)

    guard let feather = CIFilter(name: "CIGaussianBlur") else {
      return (feathered: aligned, raw: aligned)
    }
    feather.setValue(aligned.clampedToExtent(), forKey: kCIInputImageKey)
    feather.setValue(featherRadius, forKey: kCIInputRadiusKey)
    var feathered = feather.outputImage?.cropped(to: outRect) ?? aligned

    if let clamp = CIFilter(name: "CIColorClamp") {
      clamp.setValue(feathered, forKey: kCIInputImageKey)
      clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputMinComponents")
      clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
      feathered = clamp.outputImage?.cropped(to: outRect) ?? feathered
    }
    return (feathered: feathered, raw: aligned)
  }

  private func makePhotoLightLeakOverlay(
    targetSize: CGSize,
    intensity: Double,
    verticalDoor: Bool,
    curvedBarrel: Bool,
    seedMillis: Int64
  ) -> CIImage? {
    let smallW: CGFloat = 512
    let smallH = max(256, (smallW * targetSize.height / max(1.0, targetSize.width)).rounded())
    let smallSize = CGSize(width: smallW, height: smallH)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let uiImage = UIGraphicsImageRenderer(size: smallSize, format: format).image { ctx in
      let cg = ctx.cgContext
      let cs = CGColorSpaceCreateDeviceRGB()
      if verticalDoor {
        let shift = CGFloat(((Int(seedMillis / 1000) % 7) - 3)) * 0.012
        let rx = (0.91 + shift) * smallW
        let lx = (0.05 - shift * 0.6) * smallW
        let rightColors = [
          UIColor(red: 1.0, green: 0.24, blue: 0.03, alpha: 0.0).cgColor,
          UIColor(red: 1.0, green: 0.28, blue: 0.03, alpha: CGFloat(intensity * 0.72)).cgColor,
          UIColor(red: 1.0, green: 0.60, blue: 0.08, alpha: CGFloat(intensity * 0.85)).cgColor,
          UIColor(red: 1.0, green: 0.20, blue: 0.02, alpha: 0.0).cgColor,
        ] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: rightColors, locations: [0.0, 0.38, 0.55, 1.0]) {
          cg.drawLinearGradient(
            g,
            start: CGPoint(x: rx - smallW * 0.14, y: smallH * 0.5),
            end: CGPoint(x: rx + smallW * 0.10, y: smallH * 0.5),
            options: []
          )
        }
        let leftColors = [
          UIColor(red: 1.0, green: 0.18, blue: 0.02, alpha: CGFloat(intensity * 0.52)).cgColor,
          UIColor(red: 1.0, green: 0.22, blue: 0.02, alpha: 0.0).cgColor,
        ] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: leftColors, locations: [0.0, 1.0]) {
          cg.drawLinearGradient(
            g,
            start: CGPoint(x: max(0, lx - smallW * 0.05), y: smallH * 0.5),
            end: CGPoint(x: lx + smallW * 0.12, y: smallH * 0.5),
            options: []
          )
        }
      } else if curvedBarrel {
        let arcCenter = CGPoint(x: smallW * 1.16, y: smallH * 0.50)
        let r = smallW * 0.36
        let colors = [
          UIColor(red: 1.0, green: 0.38, blue: 0.14, alpha: 0.0).cgColor,
          UIColor(red: 1.0, green: 0.38, blue: 0.14, alpha: CGFloat(intensity * 0.42)).cgColor,
          UIColor(red: 1.0, green: 0.90, blue: 0.72, alpha: CGFloat(intensity * 0.72)).cgColor,
          UIColor(red: 1.0, green: 0.38, blue: 0.14, alpha: CGFloat(intensity * 0.36)).cgColor,
          UIColor(red: 1.0, green: 0.38, blue: 0.14, alpha: 0.0).cgColor,
        ] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.28, 0.50, 0.72, 1.0]) {
          cg.drawRadialGradient(
            g,
            startCenter: arcCenter,
            startRadius: r * 0.65,
            endCenter: arcCenter,
            endRadius: r * 1.35,
            options: []
          )
        }
      } else {
        let colors = [
          UIColor(red: 1.0, green: 0.35, blue: 0.10, alpha: 0.0).cgColor,
          UIColor(red: 1.0, green: 0.35, blue: 0.10, alpha: CGFloat(intensity * 0.48)).cgColor,
          UIColor(red: 1.0, green: 0.66, blue: 0.20, alpha: CGFloat(intensity * 0.62)).cgColor,
        ] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0.64, 0.88, 1.0]) {
          cg.drawLinearGradient(
            g,
            start: CGPoint(x: 0, y: smallH * 0.5),
            end: CGPoint(x: smallW, y: smallH * 0.5),
            options: []
          )
        }
      }
    }
    guard let ci = CIImage(image: uiImage) else { return nil }
    return ci.transformed(
      by: CGAffineTransform(
        scaleX: targetSize.width / smallW,
        y: targetSize.height / smallH
      )
    )
  }

  private func makePolaroidHazeOverlay(targetSize: CGSize) -> CIImage? {
    let smallW: CGFloat = 256
    let smallH = max(256, (smallW * targetSize.height / max(1.0, targetSize.width)).rounded())
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let uiImage = UIGraphicsImageRenderer(size: CGSize(width: smallW, height: smallH), format: format).image { ctx in
      let cg = ctx.cgContext
      let cs = CGColorSpaceCreateDeviceRGB()
      let colors = [
        UIColor(red: 0.847, green: 0.918, blue: 0.957, alpha: 0.26).cgColor,
        UIColor(red: 0.847, green: 0.918, blue: 0.957, alpha: 0.0).cgColor,
      ] as CFArray
      if let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(
          g,
          start: CGPoint(x: 0, y: 0),
          end: CGPoint(x: 0, y: smallH * 0.26),
          options: []
        )
      }
    }
    guard let ci = CIImage(image: uiImage) else { return nil }
    return ci.transformed(
      by: CGAffineTransform(scaleX: targetSize.width / smallW, y: targetSize.height / smallH)
    )
  }

  private func makeHolgaRoughBorderOverlay(targetSize: CGSize) -> CIImage? {
    let scale = min(1.0, 1440.0 / max(1.0, max(targetSize.width, targetSize.height)))
    let w = max(256, (targetSize.width * scale).rounded())
    let h = max(256, (targetSize.height * scale).rounded())
    let baseBorder = max(8.0, min(w, h) * 0.032)
    let cornerRad = baseBorder * 1.6
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let uiImage = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { ctx in
      let cg = ctx.cgContext
      let path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: w, height: h))
      let inner = CGRect(
        x: baseBorder,
        y: baseBorder,
        width: w - baseBorder * 2.0,
        height: h - baseBorder * 2.0
      )
      path.append(UIBezierPath(roundedRect: inner, cornerRadius: cornerRad))
      path.usesEvenOddFillRule = true
      cg.addPath(path.cgPath)
      cg.setFillColor(UIColor(red: 0.04, green: 0.035, blue: 0.043, alpha: 1.0).cgColor)
      cg.fillPath(using: .evenOdd)
    }
    guard let ci = CIImage(image: uiImage) else { return nil }
    return ci.transformed(by: CGAffineTransform(scaleX: targetSize.width / w, y: targetSize.height / h))
  }

  private func makePhotoDateStampOverlay(
    targetSize: CGSize,
    text: String,
    colorValue: Int
  ) -> CIImage? {
    // Render only the bottom-right corner strip so even 48MP photos allocate < 1 MB for the stamp!
    let stripW = min(targetSize.width, max(640.0, (targetSize.width * 0.42).rounded()))
    let stripH = min(targetSize.height, max(200.0, (targetSize.height * 0.14).rounded()))
    let fontSize = max(24.0, targetSize.width * 0.036)
    let margin = max(18.0, targetSize.width * 0.05)

    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let uiImage = UIGraphicsImageRenderer(size: CGSize(width: stripW, height: stripH), format: format).image { _ in
      let r = CGFloat((colorValue >> 16) & 0xFF) / 255.0
      let g = CGFloat((colorValue >> 8) & 0xFF) / 255.0
      let b = CGFloat(colorValue & 0xFF) / 255.0
      let mainColor = UIColor(red: r, green: g, blue: b, alpha: 0.96)
      let font = UIFont(name: "Courier-Bold", size: fontSize)
        ?? UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)
      let shadow = NSShadow()
      shadow.shadowColor = UIColor(red: r, green: g * 0.4, blue: b * 0.25, alpha: 0.90)
      shadow.shadowBlurRadius = fontSize * 0.26
      shadow.shadowOffset = .zero
      let attr = NSAttributedString(
        string: text,
        attributes: [.font: font, .foregroundColor: mainColor, .shadow: shadow]
      )
      let ts = attr.size()
      attr.draw(at: CGPoint(x: max(4, stripW - ts.width - margin), y: max(4, stripH - ts.height - margin)))
    }
    guard let ci = CIImage(image: uiImage) else { return nil }
    return ci.transformed(by: CGAffineTransform(translationX: targetSize.width - stripW, y: 0))
  }

  // MARK: - Fast Native Hardware JPEG Decode / Encode (RGBA8888)

  private func decodePhotoToRgba(
    sourcePath: String,
    outputRawPath: String,
    maxLongEdge: Int,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let sourceURL = URL(fileURLWithPath: sourcePath)
      guard let imageSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "DECODE_FAILED", message: "Cannot open JPEG source", details: nil))
        }
        return
      }

      let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: maxLongEdge,
      ]

      guard let cgImage = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "DECODE_FAILED", message: "Failed to decode thumbnail", details: nil))
        }
        return
      }

      let width = cgImage.width
      let height = cgImage.height
      let bytesPerRow = width * 4
      var rawData = Data(count: height * bytesPerRow)

      let colorSpace = CGColorSpaceCreateDeviceRGB()
      let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue

      let drawn = rawData.withUnsafeMutableBytes { ptr -> Bool in
        guard let base = ptr.baseAddress,
              let ctx = CGContext(
                data: base,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
              ) else {
          return false
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
      }

      guard drawn else {
        DispatchQueue.main.async {
          result(FlutterError(code: "DECODE_FAILED", message: "CGContext render failed", details: nil))
        }
        return
      }

      do {
        try rawData.write(to: URL(fileURLWithPath: outputRawPath), options: .atomic)
        DispatchQueue.main.async {
          result(["width": width, "height": height])
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "WRITE_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func encodeRgbaToJpeg(
    rawPath: String,
    width: Int,
    height: Int,
    outputPath: String,
    quality: Double,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let expectedSize = width * height * 4
      guard let rawData = try? Data(contentsOf: URL(fileURLWithPath: rawPath)),
            rawData.count == expectedSize,
            let provider = CGDataProvider(data: rawData as CFData) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "ENCODE_FAILED", message: "Invalid raw RGBA buffer", details: nil))
        }
        return
      }

      let colorSpace = CGColorSpaceCreateDeviceRGB()
      let bitmapInfo = CGBitmapInfo(
        rawValue: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
      )
      guard let cgImage = CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo,
        provider: provider,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
      ) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "ENCODE_FAILED", message: "Cannot construct CGImage", details: nil))
        }
        return
      }

      let outURL = URL(fileURLWithPath: outputPath)
      guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, "public.jpeg" as CFString, 1, nil) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "ENCODE_FAILED", message: "Cannot create JPEG destination", details: nil))
        }
        return
      }

      let props: [CFString: Any] = [
        kCGImageDestinationLossyCompressionQuality: max(0.5, min(1.0, quality)),
      ]
      CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
      let ok = CGImageDestinationFinalize(dest)

      DispatchQueue.main.async {
        if ok {
          result(true)
        } else {
          result(FlutterError(code: "ENCODE_FAILED", message: "Failed finalizing JPEG", details: nil))
        }
      }
    }
  }

  // MARK: - Photo EXIF + GPS Metadata

  private func embedMetadata(filePath: String, args: [String: Any]) -> Bool {
    let fileURL = URL(fileURLWithPath: filePath)
    guard let imageSource = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
          let uti = CGImageSourceGetType(imageSource) else {
      return false
    }

    let cameraMake = (args["cameraMake"] as? String) ?? "Vintage"
    let cameraModel = (args["cameraModel"] as? String) ?? "Vintage Camera"
    let lensMake = (args["lensMake"] as? String) ?? cameraMake
    let lensModel = (args["lensModel"] as? String) ?? "35mm f/2.8"
    let focalLengthMm = (args["focalLengthMm"] as? Double) ?? 35.0
    let apertureFNumber = (args["apertureFNumber"] as? Double) ?? 2.8
    let iso = (args["iso"] as? Int) ?? 400
    let filmName = (args["filmName"] as? String) ?? "35mm Film"
    let rawSourcePath = args["rawSourcePath"] as? String
    let exposureBias = (args["exposureBias"] as? Double) ?? 0.0
    let manualShutterSec = args["manualShutterSec"] as? Double

    let capturedDate: Date
    if let millis = args["capturedAtMillis"] as? Int64 {
      capturedDate = Date(timeIntervalSince1970: TimeInterval(millis) / 1000.0)
    } else if let millisInt = args["capturedAtMillis"] as? Int {
      capturedDate = Date(timeIntervalSince1970: TimeInterval(millisInt) / 1000.0)
    } else {
      capturedDate = Date()
    }

    var exposureTime: Double = 1.0 / 125.0
    if let manualShutter = manualShutterSec, manualShutter > 0 {
      exposureTime = manualShutter
    } else if let rawPath = rawSourcePath,
       let rawSource = CGImageSourceCreateWithURL(URL(fileURLWithPath: rawPath) as CFURL, nil),
       let rawProps = CGImageSourceCopyPropertiesAtIndex(rawSource, 0, nil) as? [CFString: Any],
       let rawExif = rawProps[kCGImagePropertyExifDictionary] as? [CFString: Any],
       let rawExp = rawExif[kCGImagePropertyExifExposureTime] as? Double,
       rawExp > 0 {
      exposureTime = rawExp
    }

    let exifDateFormatter = DateFormatter()
    exifDateFormatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
    exifDateFormatter.locale = Locale(identifier: "en_US_POSIX")
    let exifDateString = exifDateFormatter.string(from: capturedDate)

    let caption = "\(cameraModel) • \(lensModel) • \(filmName)"

    var metadata: [CFString: Any] = [:]

    metadata[kCGImagePropertyTIFFDictionary] = [
      kCGImagePropertyTIFFMake: cameraMake,
      kCGImagePropertyTIFFModel: cameraModel,
      kCGImagePropertyTIFFSoftware: "Vintage Camera (VC)",
      kCGImagePropertyTIFFDateTime: exifDateString,
      kCGImagePropertyTIFFImageDescription: caption,
    ]

    metadata[kCGImagePropertyExifDictionary] = [
      kCGImagePropertyExifDateTimeOriginal: exifDateString,
      kCGImagePropertyExifDateTimeDigitized: exifDateString,
      kCGImagePropertyExifLensMake: lensMake,
      kCGImagePropertyExifLensModel: lensModel,
      kCGImagePropertyExifFocalLength: focalLengthMm,
      kCGImagePropertyExifFocalLenIn35mmFilm: Int(focalLengthMm.rounded()),
      kCGImagePropertyExifFNumber: apertureFNumber,
      kCGImagePropertyExifISOSpeedRatings: [iso],
      kCGImagePropertyExifExposureBiasValue: exposureBias,
      kCGImagePropertyExifExposureTime: exposureTime,
      kCGImagePropertyExifColorSpace: 1,
      kCGImagePropertyExifUserComment: caption,
    ]

    metadata[kCGImagePropertyIPTCDictionary] = [
      kCGImagePropertyIPTCCaptionAbstract: caption,
    ]

    if let location = latestLocation ?? locationManager.location {
      let utcDateFormatter = DateFormatter()
      utcDateFormatter.timeZone = TimeZone(abbreviation: "UTC")
      utcDateFormatter.locale = Locale(identifier: "en_US_POSIX")

      utcDateFormatter.dateFormat = "yyyy:MM:dd"
      let gpsDateStamp = utcDateFormatter.string(from: location.timestamp)

      utcDateFormatter.dateFormat = "HH:mm:ss"
      let gpsTimeStamp = utcDateFormatter.string(from: location.timestamp)

      let lat = location.coordinate.latitude
      let lon = location.coordinate.longitude
      let alt = location.altitude

      var gpsDict: [CFString: Any] = [
        kCGImagePropertyGPSLatitude: abs(lat),
        kCGImagePropertyGPSLatitudeRef: lat >= 0 ? "N" : "S",
        kCGImagePropertyGPSLongitude: abs(lon),
        kCGImagePropertyGPSLongitudeRef: lon >= 0 ? "E" : "W",
        kCGImagePropertyGPSAltitude: abs(alt),
        kCGImagePropertyGPSAltitudeRef: alt >= 0 ? 0 : 1,
        kCGImagePropertyGPSDateStamp: gpsDateStamp,
        kCGImagePropertyGPSTimeStamp: gpsTimeStamp,
      ]
      if location.horizontalAccuracy >= 0 {
        gpsDict[kCGImagePropertyGPSHPositioningError] = location.horizontalAccuracy
      }
      metadata[kCGImagePropertyGPSDictionary] = gpsDict
    }

    let tempURL = fileURL.deletingPathExtension().appendingPathExtension("exif.jpg")
    guard let destination = CGImageDestinationCreateWithURL(tempURL as CFURL, uti, 1, nil) else {
      return false
    }

    var copyError: Unmanaged<CFError>?
    let copied = CGImageDestinationCopyImageSource(
      destination,
      imageSource,
      metadata as CFDictionary,
      &copyError
    )
    guard copied else {
      try? FileManager.default.removeItem(at: tempURL)
      return false
    }

    do {
      _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: tempURL)
      return true
    } catch {
      try? FileManager.default.removeItem(at: tempURL)
      return false
    }
  }

  // MARK: - Native GPU Vintage Video Filter Renderer (AVFoundation + CoreImage)

  private func renderVintageVideo(
    sourcePath: String,
    outputPath: String,
    args: [String: Any],
    result: @escaping FlutterResult
  ) {
    let sourceURL = URL(fileURLWithPath: sourcePath)
    let outputURL = URL(fileURLWithPath: outputPath)
    try? FileManager.default.removeItem(at: outputURL)

    let asset = AVURLAsset(url: sourceURL)
    guard let videoTrack = asset.tracks(withMediaType: .video).first else {
      result(FlutterError(code: "NO_VIDEO_TRACK", message: "Video track tidak ditemukan.", details: nil))
      return
    }

    let rawMatrix = (args["colorMatrix"] as? [Double]) ?? [
      1, 0, 0, 0, 0,
      0, 1, 0, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 0, 1, 0,
    ]
    let m = rawMatrix.count == 20 ? rawMatrix : [
      1, 0, 0, 0, 0,
      0, 1, 0, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 0, 1, 0,
    ]

    let shadowLift = (args["shadowLift"] as? Double) ?? 0.12
    let shadowTintVal = (args["shadowTintValue"] as? Int) ?? 0xFF1F1B16
    let highlightTintVal = (args["highlightTintValue"] as? Int) ?? 0xFFFFE5B4
    let highlightStrength = (args["highlightTintStrength"] as? Double) ?? 0.18
    let vignetteIntensity = (args["vignetteIntensity"] as? Double) ?? 0.22
    let grainIntensity = (args["grainIntensity"] as? Double) ?? 0.28
    let lightLeakIntensity = (args["lightLeakIntensity"] as? Double) ?? 0.0
    let scanlineIntensity = (args["scanlineIntensity"] as? Double) ?? 0.0
    let softness = (args["softness"] as? Double) ?? 0.0
    let clarityBoost = (args["clarityBoost"] as? Double) ?? 0.0
    let barrelDistortion = (args["barrelDistortion"] as? Double) ?? 0.0
    let chromaticAberration = (args["chromaticAberration"] as? Double) ?? 0.0
    let halationStrength = (args["halationStrength"] as? Double) ?? 0.0
    let chromaBleedIntensity = (args["chromaBleedIntensity"] as? Double) ?? 0.0
    let tapeGlitchIntensity = (args["tapeGlitchIntensity"] as? Double) ?? 0.0
    let ccdVerticalSmear = (args["ccdVerticalSmear"] as? Bool) ?? false
    let frameModeMotionBlur = (args["frameModeMotionBlur"] as? Bool) ?? false
    let letterbox16x9Matte = (args["letterbox16x9Matte"] as? Bool) ?? false
    let super8FilmEffects = (args["super8FilmEffects"] as? Bool) ?? false
    let useSonyOsd = (args["useSonyOsd"] as? Bool) ?? false
    let usePanasonicOsd = (args["usePanasonicOsd"] as? Bool) ?? false
    let panasonicTapeMode = (args["panasonicTapeMode"] as? String) ?? "SP"
    let portraitAspectRatio = (args["portraitAspectRatio"] as? Double) ?? 0.75
    let targetShortEdge = CGFloat((args["targetShortEdge"] as? Int) ?? 1080)
    let targetFps = max(15, min(60, (args["targetFps"] as? Int) ?? 30))
    let showDateStamp = (args["showDateStamp"] as? Bool) ?? false
    let dateStampText = (args["dateStampText"] as? String) ?? ""
    let sonyOsdDateTime = (args["sonyOsdDateTime"] as? String) ?? dateStampText
    let panasonicOsdDateTime = (args["panasonicOsdDateTime"] as? String) ?? dateStampText
    let cameraMake = (args["cameraMake"] as? String) ?? "Vintage"
    let cameraModel = (args["cameraModel"] as? String) ?? "Camcorder"
    let lensModel = (args["lensModel"] as? String) ?? "Standard"
    let filmName = (args["filmName"] as? String) ?? "Hi8 Tape"
    let captureOrientationName = (args["captureOrientation"] as? String) ?? "portraitUp"
    let videoCgOrient = cgOrientation(forName: captureOrientationName)
    let swapVideoDims = (videoCgOrient == .left || videoCgOrient == .right)

    // Compute oriented video dimensions & target cropped render size (even pixel sizes)
    let transformedSize = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
    let orientedW = swapVideoDims ? abs(transformedSize.height) : abs(transformedSize.width)
    let orientedH = swapVideoDims ? abs(transformedSize.width) : abs(transformedSize.height)
    let isPortrait = orientedH >= orientedW
    let targetRatio = CGFloat(isPortrait ? portraitAspectRatio : (1.0 / portraitAspectRatio))

    func even(_ v: CGFloat) -> CGFloat {
      let rounded = Int(v.rounded())
      return CGFloat(max(2, rounded - (rounded % 2)))
    }

    let outW: CGFloat
    let outH: CGFloat
    if isPortrait {
      let shortSide = min(targetShortEdge, orientedW)
      outW = even(shortSide)
      outH = even(outW / targetRatio)
    } else {
      let shortSide = min(targetShortEdge, orientedH)
      outH = even(shortSide)
      outW = even(outH * targetRatio)
    }
    let outputRect = CGRect(x: 0, y: 0, width: outW, height: outH)

    // Pre-build static overlay CIImages once (GPU-fast)
    let shadowColor = ciColor(fromArgb: shadowTintVal, alphaOverride: min(1.0, 0.60 + shadowLift))
    let highlightColor = ciColor(fromArgb: highlightTintVal, alphaOverride: min(0.32, highlightStrength * 0.65))
    let scanlineOverlay = scanlineIntensity > 0.02
      ? makeScanlineOverlay(size: outputRect.size, intensity: scanlineIntensity)
      : nil
    let lightLeakOverlay = lightLeakIntensity > 0.02
      ? makeLightLeakOverlay(size: outputRect.size, intensity: lightLeakIntensity)
      : nil
    let fisheyeHoodOverlay = barrelDistortion >= 0.25
      ? makeFisheyeHoodOverlay(size: outputRect.size)
      : nil
    let letterboxOverlay = letterbox16x9Matte
      ? makeLetterboxOverlay(size: outputRect.size)
      : nil
    let super8GateOverlay = super8FilmEffects
      ? makeSuper8FilmGateOverlay(size: outputRect.size)
      : nil
    let frameLock = NSLock()
    var previousFrameImage: CIImage? = nil
    let dateOverlay: CIImage?
    if useSonyOsd {
      dateOverlay = makeSonyOsdOverlay(
        size: outputRect.size,
        dateTimeText: showDateStamp ? sonyOsdDateTime : nil
      )
    } else if usePanasonicOsd {
      dateOverlay = makePanasonicOsdOverlay(
        size: outputRect.size,
        tapeMode: panasonicTapeMode,
        dateTimeText: showDateStamp ? panasonicOsdDateTime : nil
      )
    } else if showDateStamp && !dateStampText.isEmpty {
      dateOverlay = makeDateStampOverlay(size: outputRect.size, text: dateStampText)
    } else {
      dateOverlay = nil
    }

    let composition = AVMutableVideoComposition(asset: asset) { request in
      let rawSrc = request.sourceImage
      let src = videoCgOrient == .up ? rawSrc : rawSrc.oriented(videoCgOrient)
      let srcExtent = src.extent

      // 1. Center-crop & scale to target camcorder aspect ratio & resolution
      let srcRatio = srcExtent.width / max(1.0, srcExtent.height)
      var cropRect = srcExtent
      if srcRatio > targetRatio {
        let newW = srcExtent.height * targetRatio
        cropRect = CGRect(
          x: srcExtent.midX - newW / 2.0,
          y: srcExtent.minY,
          width: newW,
          height: srcExtent.height
        )
      } else if srcRatio < targetRatio {
        let newH = srcExtent.width / targetRatio
        cropRect = CGRect(
          x: srcExtent.minX,
          y: srcExtent.midY - newH / 2.0,
          width: srcExtent.width,
          height: newH
        )
      }

      var image = src
        .cropped(to: cropRect)
        .transformed(by: CGAffineTransform(translationX: -cropRect.minX, y: -cropRect.minY))

      let scaleX = outW / max(1.0, cropRect.width)
      let scaleY = outH / max(1.0, cropRect.height)
      image = image
        .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        .cropped(to: outputRect)

      let t = request.compositionTime.seconds
      let frameIdx = Int((t * Double(targetFps)).rounded())

      // 1A0. Super 8mm Mechanical Gate Weave (random ±1–2px X/Y jitter per frame)
      if super8FilmEffects {
        let scaleFactor = max(1.0, outW / 1080.0)
        let weaveX = CGFloat(sin(Double(frameIdx) * 2.37 + 0.6)) * 1.8 * scaleFactor
        let weaveY = CGFloat(cos(Double(frameIdx) * 3.19 + 1.4)) * 2.2 * scaleFactor
        image = image
          .clampedToExtent()
          .transformed(by: CGAffineTransform(translationX: weaveX, y: weaveY))
          .cropped(to: outputRect)
      }

      // 1A. Century Optics MK1 Death Lens Fisheye Barrel Distortion (+40%)
      if barrelDistortion >= 0.15,
         let bump = CIFilter(name: "CIBumpDistortion") {
        bump.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        bump.setValue(CIVector(x: outW * 0.5, y: outH * 0.5), forKey: kCIInputCenterKey)
        bump.setValue(hypot(outW, outH) * 0.56, forKey: kCIInputRadiusKey)
        bump.setValue(min(0.65, barrelDistortion * 1.15), forKey: kCIInputScaleKey)
        if let fisheye = bump.outputImage?.cropped(to: outputRect) {
          image = fisheye
        }
      }

      // 1A2. Canon XL1 Frame Mode subtle progressive cinema temporal motion blur
      if frameModeMotionBlur {
        frameLock.lock()
        let prev = previousFrameImage
        previousFrameImage = image
        frameLock.unlock()
        if let prevFrame = prev,
           let trailAlpha = CIFilter(name: "CIColorMatrix") {
          trailAlpha.setValue(prevFrame, forKey: kCIInputImageKey)
          trailAlpha.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
          trailAlpha.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
          trailAlpha.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
          trailAlpha.setValue(CIVector(x: 0, y: 0, z: 0, w: 0.22), forKey: "inputAVector")
          if let ghostTrail = trailAlpha.outputImage?.cropped(to: outputRect) {
            image = ghostTrail.composited(over: image).cropped(to: outputRect)
          }
        }
      }

      // 1B. Analog 240/400 TVL Softness OR Early 1995 MiniDV Aggressive Digital Unsharp Mask (+25-35%)
      if clarityBoost > 0.15,
         let unsharp = CIFilter(name: "CIUnsharpMask") {
        unsharp.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        unsharp.setValue(max(2.2, Double(outW) * 0.0026), forKey: kCIInputRadiusKey)
        unsharp.setValue(min(1.35, clarityBoost * 3.2), forKey: kCIInputIntensityKey)
        if let crisp = unsharp.outputImage?.cropped(to: outputRect) {
          image = crisp
        }
      } else if softness > 0.14,
         let blur = CIFilter(name: "CIGaussianBlur") {
        let blurRadius = max(0.7, min(3.2, softness * 3.4 * Double(outW / 1080.0)))
        blur.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        blur.setValue(blurRadius, forKey: kCIInputRadiusKey)
        if let softOut = blur.outputImage?.cropped(to: outputRect) {
          image = softOut
        }
        if chromaBleedIntensity > 0.10 && !usePanasonicOsd,
           let unsharp = CIFilter(name: "CIUnsharpMask") {
          unsharp.setValue(image, forKey: kCIInputImageKey)
          unsharp.setValue(2.2, forKey: kCIInputRadiusKey)
          unsharp.setValue(0.28, forKey: kCIInputIntensityKey)
          if let edged = unsharp.outputImage?.cropped(to: outputRect) {
            image = edged
          }
        }
      }

      // 1B2. Purple/Green Palmcorder Chromatic Aberration fringing on high-contrast edges
      if chromaticAberration > 0.35,
         let purpleExtract = CIFilter(name: "CIColorMatrix"),
         let greenExtract = CIFilter(name: "CIColorMatrix"),
         let maxCombine = CIFilter(name: "CIMaximumCompositing") {
        let caShift = max(1.5, outW * CGFloat(chromaticAberration * 0.0034))
        purpleExtract.setValue(
          image.clampedToExtent().transformed(by: CGAffineTransform(translationX: caShift, y: 0)),
          forKey: kCIInputImageKey
        )
        purpleExtract.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        purpleExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputGVector")
        purpleExtract.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        purpleExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")

        greenExtract.setValue(
          image.clampedToExtent().transformed(by: CGAffineTransform(translationX: -caShift * 0.75, y: 0)),
          forKey: kCIInputImageKey
        )
        greenExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputRVector")
        greenExtract.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        greenExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBVector")
        greenExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")

        if let purpleCh = purpleExtract.outputImage?.cropped(to: outputRect),
           let greenCh = greenExtract.outputImage?.cropped(to: outputRect) {
          maxCombine.setValue(purpleCh, forKey: kCIInputImageKey)
          maxCombine.setValue(greenCh, forKey: kCIInputBackgroundImageKey)
          if let fringed = maxCombine.outputImage?.cropped(to: outputRect) {
            image = fringed
          }
        }
      }

      // 1C. Composite Red/Orange Chroma Bleeding (Hi8 / 8mm analog tape)
      if chromaBleedIntensity > 0.05,
         let warmExtract = CIFilter(name: "CIColorMatrix"),
         let bleedBlur = CIFilter(name: "CIGaussianBlur"),
         let bleedBlend = CIFilter(name: "CILightenBlendMode") {
        let bleedShiftX = max(2.5, outW * 0.0045)
        warmExtract.setValue(image, forKey: kCIInputImageKey)
        warmExtract.setValue(CIVector(x: 1.0, y: 0.0, z: 0.0, w: 0), forKey: "inputRVector")
        warmExtract.setValue(CIVector(x: 0.0, y: 0.32, z: 0.0, w: 0), forKey: "inputGVector")
        warmExtract.setValue(CIVector(x: 0.0, y: 0.0, z: 0.05, w: 0), forKey: "inputBVector")
        warmExtract.setValue(
          CIVector(x: 0, y: 0, z: 0, w: min(0.38, chromaBleedIntensity * 0.42)),
          forKey: "inputAVector"
        )
        if let warmOnly = warmExtract.outputImage {
          bleedBlur.setValue(
            warmOnly
              .clampedToExtent()
              .transformed(by: CGAffineTransform(translationX: bleedShiftX, y: 0)),
            forKey: kCIInputImageKey
          )
          bleedBlur.setValue(max(2.5, outW * 0.0035), forKey: kCIInputRadiusKey)
          if let bled = bleedBlur.outputImage?.cropped(to: outputRect) {
            bleedBlend.setValue(bled, forKey: kCIInputImageKey)
            bleedBlend.setValue(image, forKey: kCIInputBackgroundImageKey)
            if let out = bleedBlend.outputImage?.cropped(to: outputRect) {
              image = out
            }
          }
        }
      }

      // 1D. CCD Highlight Blooming OR Super 8mm Red-Orange Celluloid Halation (15–20%)
      if super8FilmEffects && halationStrength > 0.08,
         let hiExtract = CIFilter(name: "CIColorMatrix"),
         let redBlur = CIFilter(name: "CIGaussianBlur"),
         let redTint = CIFilter(name: "CIColorMatrix"),
         let haloBlend = CIFilter(name: "CIScreenBlendMode") {
        hiExtract.setValue(image, forKey: kCIInputImageKey)
        hiExtract.setValue(CIVector(x: 4.5, y: 0, z: 0, w: 0), forKey: "inputRVector")
        hiExtract.setValue(CIVector(x: 0, y: 4.5, z: 0, w: 0), forKey: "inputGVector")
        hiExtract.setValue(CIVector(x: 0, y: 0, z: 4.5, w: 0), forKey: "inputBVector")
        hiExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        hiExtract.setValue(CIVector(x: -3.4, y: -3.4, z: -3.4, w: 0), forKey: "inputBiasVector")

        if var brights = hiExtract.outputImage?.cropped(to: outputRect) {
          if let clamp = CIFilter(name: "CIColorClamp") {
            clamp.setValue(brights, forKey: kCIInputImageKey)
            clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
            clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
            brights = clamp.outputImage?.cropped(to: outputRect) ?? brights
          }
          redBlur.setValue(brights.clampedToExtent(), forKey: kCIInputImageKey)
          redBlur.setValue(max(10.0, Double(outW) * 0.015), forKey: kCIInputRadiusKey)
          if let blurredHalo = redBlur.outputImage?.cropped(to: outputRect) {
            redTint.setValue(blurredHalo, forKey: kCIInputImageKey)
            redTint.setValue(CIVector(x: 1.0, y: 0, z: 0, w: 0), forKey: "inputRVector")
            redTint.setValue(CIVector(x: 0, y: 0.28, z: 0, w: 0), forKey: "inputGVector")
            redTint.setValue(CIVector(x: 0, y: 0, z: 0.08, w: 0), forKey: "inputBVector")
            redTint.setValue(
              CIVector(x: 0, y: 0, z: 0, w: min(0.42, halationStrength * 0.95)),
              forKey: "inputAVector"
            )
            if let redGlow = redTint.outputImage {
              haloBlend.setValue(redGlow, forKey: kCIInputImageKey)
              haloBlend.setValue(image, forKey: kCIInputBackgroundImageKey)
              if let out = haloBlend.outputImage?.cropped(to: outputRect) {
                image = out
              }
            }
          }
        }
      } else if halationStrength > 0.08,
         let bloom = CIFilter(name: "CIBloom") {
        bloom.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        bloom.setValue(max(8.0, outW * 0.014), forKey: kCIInputRadiusKey)
        bloom.setValue(min(0.85, halationStrength * 1.15), forKey: kCIInputIntensityKey)
        if let bloomed = bloom.outputImage?.cropped(to: outputRect) {
          image = bloomed
        }
      }

      // 1E. Sony 3CCD Vertical Smear on hard-clipped bright lights / sunlight
      if ccdVerticalSmear,
         let clipExtract = CIFilter(name: "CIColorMatrix"),
         let smearBlur = CIFilter(name: "CIMotionBlur"),
         let smearAlpha = CIFilter(name: "CIColorMatrix"),
         let smearBlend = CIFilter(name: "CIScreenBlendMode") {
        clipExtract.setValue(image, forKey: kCIInputImageKey)
        clipExtract.setValue(CIVector(x: 8.0, y: 0, z: 0, w: 0), forKey: "inputRVector")
        clipExtract.setValue(CIVector(x: 0, y: 8.0, z: 0, w: 0), forKey: "inputGVector")
        clipExtract.setValue(CIVector(x: 0, y: 0, z: 8.0, w: 0), forKey: "inputBVector")
        clipExtract.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        clipExtract.setValue(CIVector(x: -7.1, y: -7.1, z: -7.1, w: 0), forKey: "inputBiasVector")

        if var clipped = clipExtract.outputImage?.cropped(to: outputRect) {
          if let clamp = CIFilter(name: "CIColorClamp") {
            clamp.setValue(clipped, forKey: kCIInputImageKey)
            clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
            clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
            clipped = clamp.outputImage?.cropped(to: outputRect) ?? clipped
          }
          smearBlur.setValue(clipped.clampedToExtent(), forKey: kCIInputImageKey)
          smearBlur.setValue(Double.pi / 2.0, forKey: kCIInputAngleKey)
          smearBlur.setValue(max(55.0, Double(outH) * 0.18), forKey: kCIInputRadiusKey)
          if let verticalStreak = smearBlur.outputImage?.cropped(to: outputRect) {
            smearAlpha.setValue(verticalStreak, forKey: kCIInputImageKey)
            smearAlpha.setValue(CIVector(x: 0.90, y: 0, z: 0, w: 0), forKey: "inputRVector")
            smearAlpha.setValue(CIVector(x: 0, y: 0.96, z: 0, w: 0), forKey: "inputGVector")
            smearAlpha.setValue(CIVector(x: 0, y: 0, z: 1.0, w: 0), forKey: "inputBVector")
            smearAlpha.setValue(CIVector(x: 0, y: 0, z: 0, w: 0.30), forKey: "inputAVector")
            if let attenuated = smearAlpha.outputImage {
              smearBlend.setValue(attenuated, forKey: kCIInputImageKey)
              smearBlend.setValue(image, forKey: kCIInputBackgroundImageKey)
              if let out = smearBlend.outputImage?.cropped(to: outputRect) {
                image = out
              }
            }
          }
        }
      }

      // 2. 4x5 Vintage Color Matrix
      if let matrixFilter = CIFilter(name: "CIColorMatrix") {
        matrixFilter.setValue(image, forKey: kCIInputImageKey)
        matrixFilter.setValue(CIVector(x: m[0], y: m[1], z: m[2], w: m[3]), forKey: "inputRVector")
        matrixFilter.setValue(CIVector(x: m[5], y: m[6], z: m[7], w: m[8]), forKey: "inputGVector")
        matrixFilter.setValue(CIVector(x: m[10], y: m[11], z: m[12], w: m[13]), forKey: "inputBVector")
        matrixFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        matrixFilter.setValue(
          CIVector(x: m[4] / 255.0, y: m[9] / 255.0, z: m[14] / 255.0, w: 0),
          forKey: "inputBiasVector"
        )
        if let graded = matrixFilter.outputImage {
          image = graded.cropped(to: outputRect)
        }
      }

      // 3. Lifted Matte Shadow Split-Tone (CILightenBlendMode)
      if shadowLift > 0.02,
         let lighten = CIFilter(name: "CILightenBlendMode") {
        let shadowLayer = CIImage(color: shadowColor).cropped(to: outputRect)
        lighten.setValue(shadowLayer, forKey: kCIInputImageKey)
        lighten.setValue(image, forKey: kCIInputBackgroundImageKey)
        if let out = lighten.outputImage {
          image = out.cropped(to: outputRect)
        }
      }

      // 4. Highlight Split-Tone Warmth (CISoftLightBlendMode)
      if highlightStrength > 0.02,
         let softLight = CIFilter(name: "CISoftLightBlendMode") {
        let hiLayer = CIImage(color: highlightColor).cropped(to: outputRect)
        softLight.setValue(hiLayer, forKey: kCIInputImageKey)
        softLight.setValue(image, forKey: kCIInputBackgroundImageKey)
        if let out = softLight.outputImage {
          image = out.cropped(to: outputRect)
        }
      }

      // 5. Optical Vignette
      if vignetteIntensity > 0.02,
         let vignette = CIFilter(name: "CIVignette") {
        vignette.setValue(image, forKey: kCIInputImageKey)
        vignette.setValue(vignetteIntensity * 2.5, forKey: kCIInputIntensityKey)
        vignette.setValue(1.5, forKey: kCIInputRadiusKey)
        if let out = vignette.outputImage {
          image = out.cropped(to: outputRect)
        }
      }

      // 5B. Super 8mm Mechanical Shutter Exposure Flicker (±3% per frame)
      if super8FilmEffects,
         let flickerFilter = CIFilter(name: "CIColorMatrix") {
        let flicker = 1.0 + sin(Double(frameIdx) * 1.93 + cos(Double(frameIdx) * 3.17)) * 0.032
        flickerFilter.setValue(image, forKey: kCIInputImageKey)
        flickerFilter.setValue(CIVector(x: flicker, y: 0, z: 0, w: 0), forKey: "inputRVector")
        flickerFilter.setValue(CIVector(x: 0, y: flicker, z: 0, w: 0), forKey: "inputGVector")
        flickerFilter.setValue(CIVector(x: 0, y: 0, z: flicker, w: 0), forKey: "inputBVector")
        flickerFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        if let flickered = flickerFilter.outputImage?.cropped(to: outputRect) {
          image = flickered
        }
      }

      // 6. Animated Film Grain (Chunky 2.4x for Super 8mm) or Dynamic Low-Light Chroma Noise (Hi8 / VHS)
      if grainIntensity > 0.03,
         let noiseGen = CIFilter(name: "CIRandomGenerator")?.outputImage,
         let alphaAdjust = CIFilter(name: "CIColorMatrix"),
         let grainBlend = CIFilter(name: "CISoftLightBlendMode") {
        let shiftX = CGFloat((t * 317.0).truncatingRemainder(dividingBy: 500.0))
        let shiftY = CGFloat((t * 193.0).truncatingRemainder(dividingBy: 500.0))
        let grainScale: CGFloat = super8FilmEffects ? 2.4 : 1.0
        let movedNoise = noiseGen
          .transformed(
            by: CGAffineTransform(translationX: shiftX, y: shiftY)
              .scaledBy(x: grainScale, y: grainScale)
          )
          .cropped(to: outputRect)

        let grainAlpha = super8FilmEffects
          ? min(0.42, grainIntensity * 0.95)
          : min(0.28, grainIntensity * 0.34)
        alphaAdjust.setValue(movedNoise, forKey: kCIInputImageKey)
        if chromaBleedIntensity > 0.10 {
          // Dynamic RGB chroma speckle noise for Hi8/VHS low-light character
          alphaAdjust.setValue(CIVector(x: 0.62, y: 0.22, z: 0.16, w: 0), forKey: "inputRVector")
          alphaAdjust.setValue(CIVector(x: 0.20, y: 0.56, z: 0.24, w: 0), forKey: "inputGVector")
          alphaAdjust.setValue(CIVector(x: 0.18, y: 0.22, z: 0.60, w: 0), forKey: "inputBVector")
        } else {
          alphaAdjust.setValue(CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), forKey: "inputRVector")
          alphaAdjust.setValue(CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), forKey: "inputGVector")
          alphaAdjust.setValue(CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0), forKey: "inputBVector")
        }
        alphaAdjust.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAlpha), forKey: "inputAVector")

        if let styledGrain = alphaAdjust.outputImage {
          grainBlend.setValue(styledGrain, forKey: kCIInputImageKey)
          grainBlend.setValue(image, forKey: kCIInputBackgroundImageKey)
          if let out = grainBlend.outputImage {
            image = out.cropped(to: outputRect)
          }
        }
      }

      // 6B. Occasional 8mm Magnetic Tape Tracking Glitches (thin static bar + horizontal jitter)
      if tapeGlitchIntensity > 0.05 {
        let cyclePeriod = tapeGlitchIntensity > 0.45 ? 2.1 : 3.4
        let phase = t.truncatingRemainder(dividingBy: cyclePeriod)
        let burstDuration = 0.14 + tapeGlitchIntensity * 0.08
        if phase < burstDuration,
           let noiseGen = CIFilter(name: "CIRandomGenerator")?.outputImage,
           let alphaMat = CIFilter(name: "CIColorMatrix") {
          let cycleIndex = floor(t / cyclePeriod)
          let bandNormY = CGFloat((cycleIndex * 0.37 + phase * 1.4).truncatingRemainder(dividingBy: 0.85))
          let bandH = max(8.0, outH * CGFloat(0.012 + tapeGlitchIntensity * 0.014))
          let bandY = max(0, min(outH - bandH, bandNormY * outH))
          let glitchRect = CGRect(x: 0, y: bandY, width: outW, height: bandH)

          // Slight horizontal tracking pull on the glitch band
          let jitterX = CGFloat(((Int(t * 60) % 2 == 0) ? 1.0 : -1.0) * (4.0 + tapeGlitchIntensity * 8.0))
          let shiftedStrip = image
            .clampedToExtent()
            .transformed(by: CGAffineTransform(translationX: jitterX, y: 0))
            .cropped(to: glitchRect)
          image = shiftedStrip.composited(over: image).cropped(to: outputRect)

          let staticStrip = noiseGen
            .transformed(by: CGAffineTransform(translationX: CGFloat(t * 421.0), y: CGFloat(t * 179.0)))
            .cropped(to: glitchRect)
          alphaMat.setValue(staticStrip, forKey: kCIInputImageKey)
          alphaMat.setValue(CIVector(x: 0.75, y: 0.15, z: 0.10, w: 0), forKey: "inputRVector")
          alphaMat.setValue(CIVector(x: 0.15, y: 0.75, z: 0.10, w: 0), forKey: "inputGVector")
          alphaMat.setValue(CIVector(x: 0.10, y: 0.15, z: 0.75, w: 0), forKey: "inputBVector")
          alphaMat.setValue(
            CIVector(x: 0, y: 0, z: 0, w: min(0.55, 0.25 + tapeGlitchIntensity * 0.42)),
            forKey: "inputAVector"
          )
          if let staticBar = alphaMat.outputImage {
            image = staticBar.composited(over: image).cropped(to: outputRect)
          }
        }
      }

      // 6C. Continuous VHS-C Bottom/Top Head-Switching Edge Jitter
      if usePanasonicOsd {
        let frameIdx = Int((t * Double(targetFps)).rounded())
        let jitterDir: CGFloat = (frameIdx % 2 == 0) ? 1.0 : -1.0
        let bottomH = max(14.0, outH * 0.022)
        // CoreImage origin (0,0) is bottom-left!
        let bottomRect = CGRect(x: 0, y: 0, width: outW, height: bottomH)
        let bottomShift = jitterDir * max(5.0, outW * 0.008)
        let bottomStrip = image
          .clampedToExtent()
          .transformed(by: CGAffineTransform(translationX: bottomShift, y: 0))
          .cropped(to: bottomRect)
        image = bottomStrip.composited(over: image).cropped(to: outputRect)

        let topH = max(6.0, outH * 0.009)
        let topRect = CGRect(x: 0, y: outH - topH, width: outW, height: topH)
        let topStrip = image
          .clampedToExtent()
          .transformed(by: CGAffineTransform(translationX: -bottomShift * 0.55, y: 0))
          .cropped(to: topRect)
        image = topStrip.composited(over: image).cropped(to: outputRect)
      }

      // 6D. Super 8mm Transient Dust Specks, Gate Hair, & Vertical Film Scratches
      if super8FilmEffects,
         let dustLayer = self.makeSuper8DustScratchOverlay(size: outputRect.size, frameIndex: frameIdx) {
        image = dustLayer.composited(over: image).cropped(to: outputRect)
      }

      // 7. Pre-rendered MK1 Fisheye Hood, 16:9 Matte, Super 8 Film Gate, Light Leak, Scanlines, & OSD
      if let hood = fisheyeHoodOverlay {
        image = hood.composited(over: image).cropped(to: outputRect)
      }
      if let matte = letterboxOverlay {
        image = matte.composited(over: image).cropped(to: outputRect)
      }
      if let leak = lightLeakOverlay {
        image = leak.composited(over: image).cropped(to: outputRect)
      }
      if let super8Gate = super8GateOverlay {
        image = super8Gate.composited(over: image).cropped(to: outputRect)
      }
      if let scanlines = scanlineOverlay {
        let isOddField = Int((t * Double(targetFps)).rounded()) % 2 == 1
        let fieldLines = isOddField
          ? scanlines.transformed(by: CGAffineTransform(translationX: 0, y: 1.5)).cropped(to: outputRect)
          : scanlines
        image = fieldLines.composited(over: image).cropped(to: outputRect)
      }
      if let stamp = dateOverlay {
        image = stamp.composited(over: image).cropped(to: outputRect)
      }

      request.finish(with: image, context: nil)
    }

    composition.renderSize = outputRect.size
    composition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(targetFps))

    guard let exportSession = AVAssetExportSession(
      asset: asset,
      presetName: AVAssetExportPresetHighestQuality
    ) else {
      result(FlutterError(code: "EXPORT_INIT_FAILED", message: "Gagal membuat export session.", details: nil))
      return
    }

    exportSession.outputURL = outputURL
    exportSession.outputFileType = .mov
    exportSession.videoComposition = composition
    exportSession.shouldOptimizeForNetworkUse = true

    // QuickTime metadata: camera make/model, lens/film description, and ISO 6709 GPS
    var qtMetadata: [AVMetadataItem] = []
    qtMetadata.append(makeQtMetadataItem(identifier: .quickTimeMetadataMake, value: cameraMake))
    qtMetadata.append(makeQtMetadataItem(identifier: .quickTimeMetadataModel, value: cameraModel))
    qtMetadata.append(makeQtMetadataItem(identifier: .quickTimeMetadataSoftware, value: "Vintage Camera (VC)"))
    qtMetadata.append(
      makeQtMetadataItem(
        identifier: .quickTimeMetadataDescription,
        value: "\(cameraModel) • \(lensModel) • \(filmName)"
      )
    )
    if let location = latestLocation ?? locationManager.location {
      let lat = location.coordinate.latitude
      let lon = location.coordinate.longitude
      let alt = location.altitude
      let iso6709 = String(format: "%+08.4f%+09.4f%+.1f/", lat, lon, alt)
      qtMetadata.append(
        makeQtMetadataItem(identifier: .quickTimeMetadataLocationISO6709, value: iso6709)
      )
    }
    exportSession.metadata = qtMetadata

    exportSession.exportAsynchronously {
      DispatchQueue.main.async {
        switch exportSession.status {
        case .completed:
          result(outputPath)
        default:
          let message = exportSession.error?.localizedDescription ?? "Render video gagal."
          result(FlutterError(code: "EXPORT_FAILED", message: message, details: nil))
        }
      }
    }
  }

  private func makeQtMetadataItem(identifier: AVMetadataIdentifier, value: String) -> AVMetadataItem {
    let item = AVMutableMetadataItem()
    item.identifier = identifier
    item.value = value as NSString
    item.dataType = kCMMetadataBaseDataType_UTF8 as String
    return item
  }

  private func ciColor(fromArgb argb: Int, alphaOverride: Double) -> CIColor {
    let r = CGFloat((argb >> 16) & 0xFF) / 255.0
    let g = CGFloat((argb >> 8) & 0xFF) / 255.0
    let b = CGFloat(argb & 0xFF) / 255.0
    return CIColor(red: r, green: g, blue: b, alpha: CGFloat(alphaOverride))
  }

  private func makeScanlineOverlay(size: CGSize, intensity: Double) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { ctx in
      let cg = ctx.cgContext
      let lineSpacing = max(4.0, (size.height / 260.0).rounded())
      let lineAlpha = CGFloat(min(0.28, intensity * 0.42))
      cg.setFillColor(UIColor(white: 0.0, alpha: lineAlpha).cgColor)
      var y: CGFloat = 0
      while y < size.height {
        cg.fill(CGRect(x: 0, y: y, width: size.width, height: max(1.0, lineSpacing * 0.35)))
        y += lineSpacing
      }
    }
    return CIImage(image: uiImage)
  }

  /// Iconic Kodak Super 8mm overscan film-gate border with rounded corners
  /// and the classic rectangular left sprocket perforation cutout.
  private func makeSuper8FilmGateOverlay(size: CGSize) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { ctx in
      let cg = ctx.cgContext
      let leftMargin = size.width * 0.085
      let rightMargin = size.width * 0.032
      let topBottomMargin = size.height * 0.036
      let cornerRadius = size.width * 0.048

      let fullRect = CGRect(origin: .zero, size: size)
      let gateRect = CGRect(
        x: leftMargin,
        y: topBottomMargin,
        width: size.width - leftMargin - rightMargin,
        height: size.height - topBottomMargin * 2.0
      )

      let path = UIBezierPath(rect: fullRect)
      path.append(UIBezierPath(roundedRect: gateRect, cornerRadius: cornerRadius))
      path.usesEvenOddFillRule = true

      cg.saveGState()
      cg.addPath(path.cgPath)
      cg.setFillColor(UIColor(red: 0.03, green: 0.025, blue: 0.025, alpha: 1.0).cgColor)
      cg.fillPath(using: .evenOdd)
      cg.restoreGState()

      // Left sprocket perforation hole (centered vertically in the left film margin)
      let sprocketW = leftMargin * 0.62
      let sprocketH = size.height * 0.145
      let sprocketRect = CGRect(
        x: leftMargin * 0.44 - sprocketW * 0.5,
        y: size.height * 0.5 - sprocketH * 0.5,
        width: sprocketW,
        height: sprocketH
      )
      let sprocketPath = UIBezierPath(
        roundedRect: sprocketRect,
        cornerRadius: sprocketW * 0.24
      )
      cg.setFillColor(UIColor(red: 1.0, green: 0.91, blue: 0.78, alpha: 0.85).cgColor)
      cg.addPath(sprocketPath.cgPath)
      cg.fillPath()
    }
    return CIImage(image: uiImage)
  }

  /// Renders subtle per-frame transient celluloid dust specks & vertical hairline film scratches.
  private func makeSuper8DustScratchOverlay(size: CGSize, frameIndex: Int) -> CIImage? {
    let smallSize = CGSize(
      width: max(240, (size.width * 0.35).rounded()),
      height: max(320, (size.height * 0.35).rounded())
    )
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: smallSize, format: format)
    let uiImage = renderer.image { ctx in
      let cg = ctx.cgContext

      // Deterministic hash per frame for organic dust & occasional vertical scratch
      func hash(_ n: Int) -> Double {
        let x = sin(Double(n) * 12.9898 + 78.233) * 43758.5453
        return x - floor(x)
      }

      // Faint vertical celluloid scratch drifting gently across frames
      if hash(frameIndex / 3 + 17) > 0.38 {
        let sx = CGFloat(0.18 + hash(frameIndex / 5 + 31) * 0.72) * smallSize.width
        let alpha = CGFloat(0.10 + hash(frameIndex + 7) * 0.16)
        cg.setStrokeColor(UIColor(white: hash(frameIndex) > 0.5 ? 0.95 : 0.08, alpha: alpha).cgColor)
        cg.setLineWidth(1.0)
        cg.move(to: CGPoint(x: sx, y: 0))
        cg.addLine(to: CGPoint(x: sx + CGFloat(hash(frameIndex + 3) - 0.5) * 2.0, y: smallSize.height))
        cg.strokePath()
      }

      // 3 transient single-frame black/white dust specks
      for i in 0..<3 {
        let seed = frameIndex * 13 + i * 7
        if hash(seed) > 0.45 {
          let dx = CGFloat(0.14 + hash(seed + 1) * 0.78) * smallSize.width
          let dy = CGFloat(0.08 + hash(seed + 2) * 0.84) * smallSize.height
          let r = CGFloat(0.8 + hash(seed + 3) * 1.8)
          let isWhite = hash(seed + 4) > 0.45
          cg.setFillColor(
            UIColor(white: isWhite ? 0.96 : 0.05, alpha: CGFloat(0.30 + hash(seed + 5) * 0.35)).cgColor
          )
          cg.fillEllipse(in: CGRect(x: dx, y: dy, width: r, height: r * 1.25))
        }
      }
    }
    guard let ci = CIImage(image: uiImage) else { return nil }
    let sx = size.width / smallSize.width
    let sy = size.height / smallSize.height
    return ci.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
  }

  /// Indie-cinema 16:9 black letterbox bars (12.5% top & bottom) inside a 4:3 Canon XL1 frame.
  private func makeLetterboxOverlay(size: CGSize) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { ctx in
      let cg = ctx.cgContext
      let barH = (size.height * 0.125).rounded()
      cg.setFillColor(UIColor.black.cgColor)
      cg.fill(CGRect(x: 0, y: 0, width: size.width, height: barH))
      cg.fill(CGRect(x: 0, y: size.height - barH, width: size.width, height: barH))
    }
    return CIImage(image: uiImage)
  }

  /// Iconic Century Optics MK1 Death Lens heavy black circular corner vignette for VX1000 4:3.
  private func makeFisheyeHoodOverlay(size: CGSize) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { ctx in
      let cg = ctx.cgContext
      let cs = CGColorSpaceCreateDeviceRGB()
      let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
      let outerRadius = hypot(size.width, size.height) * 0.52
      let colors = [
        UIColor(white: 0.0, alpha: 0.0).cgColor,
        UIColor(white: 0.0, alpha: 0.0).cgColor,
        UIColor(white: 0.0, alpha: 0.88).cgColor,
        UIColor(white: 0.0, alpha: 1.0).cgColor,
      ] as CFArray
      if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.72, 0.87, 1.0]) {
        cg.drawRadialGradient(
          grad,
          startCenter: center,
          startRadius: 0,
          endCenter: center,
          endRadius: outerRadius,
          options: [.drawsAfterEndLocation]
        )
      }
    }
    return CIImage(image: uiImage)
  }

  private func makeLightLeakOverlay(size: CGSize, intensity: Double) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { ctx in
      let cg = ctx.cgContext
      let cs = CGColorSpaceCreateDeviceRGB()
      let colors = [
        UIColor(red: 1.0, green: 0.38, blue: 0.12, alpha: 0.0).cgColor,
        UIColor(red: 1.0, green: 0.38, blue: 0.12, alpha: CGFloat(intensity * 0.36)).cgColor,
        UIColor(red: 1.0, green: 0.66, blue: 0.20, alpha: CGFloat(intensity * 0.48)).cgColor,
      ] as CFArray
      if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.64, 0.88, 1.0]) {
        cg.drawLinearGradient(
          grad,
          start: CGPoint(x: 0, y: size.height / 2),
          end: CGPoint(x: size.width, y: size.height / 2),
          options: []
        )
      }
    }
    return CIImage(image: uiImage)
  }

  /// Authentic 1990s Sony Handycam Hi8 pixel OSD (white/green SP Hi8, battery bar, date/time).
  private func makeSonyOsdOverlay(size: CGSize, dateTimeText: String?) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { ctx in
      let cg = ctx.cgContext
      let margin = size.width * 0.045
      let fontSize = max(22.0, size.width * 0.032)
      let font = UIFont(name: "Courier-Bold", size: fontSize)
        ?? UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)

      let pixelShadow = NSShadow()
      pixelShadow.shadowColor = UIColor.black.withAlphaComponent(0.92)
      pixelShadow.shadowOffset = CGSize(width: 2.0, height: 2.0)
      pixelShadow.shadowBlurRadius = 1.5

      let whiteAttrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: UIColor(red: 0.95, green: 0.97, blue: 0.94, alpha: 0.96),
        .shadow: pixelShadow,
      ]
      let greenAttrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: UIColor(red: 0.43, green: 0.91, blue: 0.72, alpha: 0.96),
        .shadow: pixelShadow,
      ]

      // Top-left: "SP  Hi8"
      let spText = NSAttributedString(string: "SP ", attributes: whiteAttrs)
      let hi8Text = NSAttributedString(string: "Hi8", attributes: greenAttrs)
      spText.draw(at: CGPoint(x: margin, y: margin))
      hi8Text.draw(at: CGPoint(x: margin + spText.size().width, y: margin))

      // Top-right: Pixel battery icon + "90MIN"
      let minText = NSAttributedString(string: "90MIN", attributes: whiteAttrs)
      let minSize = minText.size()
      let minOrigin = CGPoint(x: size.width - minSize.width - margin, y: margin)
      minText.draw(at: minOrigin)

      let batH = fontSize * 0.62
      let batW = batH * 2.1
      let batX = minOrigin.x - batW - fontSize * 0.45
      let batY = margin + (minSize.height - batH) * 0.5
      cg.setStrokeColor(UIColor(red: 0.95, green: 0.97, blue: 0.94, alpha: 0.96).cgColor)
      cg.setLineWidth(max(2.0, fontSize * 0.08))
      cg.stroke(CGRect(x: batX, y: batY, width: batW, height: batH))
      cg.setFillColor(UIColor(red: 0.95, green: 0.97, blue: 0.94, alpha: 0.96).cgColor)
      cg.fill(CGRect(x: batX + batW, y: batY + batH * 0.25, width: fontSize * 0.14, height: batH * 0.5))

      let segGap = max(2.0, batW * 0.06)
      let segW = (batW - segGap * 5) / 4.0
      cg.setFillColor(UIColor(red: 0.43, green: 0.91, blue: 0.72, alpha: 0.96).cgColor)
      for i in 0..<4 {
        let sx = batX + segGap + CGFloat(i) * (segW + segGap)
        cg.fill(CGRect(x: sx, y: batY + segGap, width: segW, height: batH - segGap * 2))
      }

      // Bottom-left: Classic Sony date & time stamp
      if let stamp = dateTimeText, !stamp.isEmpty {
        let attrStamp = NSAttributedString(string: stamp, attributes: whiteAttrs)
        let stampSize = attrStamp.size()
        let stampOrigin = CGPoint(x: margin, y: size.height - stampSize.height - margin)
        attrStamp.draw(at: stampOrigin)
      }
    }
    return CIImage(image: uiImage)
  }

  /// Authentic 1990s Panasonic Palmcorder VHS-C pixelated OSD:
  /// yellow-white text with thick black outline (e.g. "DEC. 21 2026" & SP/SLP).
  private func makePanasonicOsdOverlay(
    size: CGSize,
    tapeMode: String,
    dateTimeText: String?
  ) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { _ in
      let margin = size.width * 0.045
      let fontSize = max(24.0, size.width * 0.035)
      let font = UIFont(name: "Courier-Bold", size: fontSize)
        ?? UIFont.monospacedSystemFont(ofSize: fontSize, weight: .black)

      let outlinedYellowAttrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: UIColor(red: 1.0, green: 0.95, blue: 0.69, alpha: 0.98),
        .strokeColor: UIColor.black,
        .strokeWidth: -5.0,
      ]

      // Top-left: "SP  VHS-C" or "SLP  VHS-C"
      let modeText = NSAttributedString(
        string: "\(tapeMode)  VHS-C",
        attributes: outlinedYellowAttrs
      )
      modeText.draw(at: CGPoint(x: margin, y: margin))

      // Bottom-left: Classic Panasonic outlined date & time ("DEC. 21 2026")
      if let stamp = dateTimeText, !stamp.isEmpty {
        let attrStamp = NSAttributedString(string: stamp, attributes: outlinedYellowAttrs)
        let stampSize = attrStamp.size()
        let stampOrigin = CGPoint(x: margin, y: size.height - stampSize.height - margin)
        attrStamp.draw(at: stampOrigin)
      }
    }
    return CIImage(image: uiImage)
  }

  private func makeDateStampOverlay(size: CGSize, text: String) -> CIImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { _ in
      let fontSize = max(24.0, size.width * 0.036)
      let font = UIFont(name: "Courier-Bold", size: fontSize)
        ?? UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)

      let shadow = NSShadow()
      shadow.shadowColor = UIColor(red: 1.0, green: 0.22, blue: 0.0, alpha: 0.9)
      shadow.shadowBlurRadius = fontSize * 0.25
      shadow.shadowOffset = .zero

      let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: UIColor(red: 1.0, green: 0.54, blue: 0.18, alpha: 0.95),
        .shadow: shadow,
      ]
      let attrText = NSAttributedString(string: text, attributes: attrs)
      let textSize = attrText.size()
      let margin = size.width * 0.045
      let origin = CGPoint(
        x: size.width - textSize.width - margin,
        y: size.height - textSize.height - margin
      )
      attrText.draw(at: origin)
    }
    return CIImage(image: uiImage)
  }
}

// MARK: - Native Hardware Depth Map Capture via AVCapturePhotoOutput (LiDAR / Dual / Triple / TrueDepth)

private final class DepthPhotoCapturer: NSObject, AVCapturePhotoCaptureDelegate {
  private let sessionQueue = DispatchQueue(label: "com.neizshya.vintagecamera.depthSession")
  private var session: AVCaptureSession?
  private var photoOutput: AVCapturePhotoOutput?
  private var activeResult: FlutterResult?
  private var activeOutputPath: String = ""
  private var activeDepthOutputPath: String = ""
  private var activeIsFront: Bool = false
  private var timeoutWorkItem: DispatchWorkItem?
  private var fallbackOrientation: UIDeviceOrientation = .portrait

  func updateFallbackOrientation(_ orientation: UIDeviceOrientation) {
    sessionQueue.async { [weak self] in
      self?.fallbackOrientation = orientation
    }
  }

  private func discoverDepthDevice(isFront: Bool) -> AVCaptureDevice? {
    let position: AVCaptureDevice.Position = isFront ? .front : .back
    let deviceTypes: [AVCaptureDevice.DeviceType]
    if isFront {
      deviceTypes = [.builtInTrueDepthCamera]
    } else if #available(iOS 15.4, *) {
      deviceTypes = [
        .builtInTripleCamera,
        .builtInLiDARDepthCamera,
        .builtInDualWideCamera,
        .builtInDualCamera,
      ]
    } else {
      deviceTypes = [
        .builtInTripleCamera,
        .builtInDualWideCamera,
        .builtInDualCamera,
      ]
    }

    let discovery = AVCaptureDevice.DiscoverySession(
      deviceTypes: deviceTypes,
      mediaType: .video,
      position: position
    )
    for device in discovery.devices {
      if device.formats.contains(where: { !$0.supportedDepthDataFormats.isEmpty }) {
        return device
      }
    }
    return nil
  }

  func hasDepthCamera(isFront: Bool) -> Bool {
    return discoverDepthDevice(isFront: isFront) != nil
  }

  func capture(
    outputPath: String,
    depthOutputPath: String,
    isFront: Bool,
    zoom: Double,
    flashModeRaw: String,
    exposureOffset: Double,
    focusX: Double?,
    focusY: Double?,
    result: @escaping FlutterResult
  ) {
    sessionQueue.async { [weak self] in
      guard let self = self else { return }
      guard self.activeResult == nil else {
        DispatchQueue.main.async {
          result(FlutterError(code: "BUSY", message: "Depth capture already running", details: nil))
        }
        return
      }

      guard let device = self.discoverDepthDevice(isFront: isFront) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "DEPTH_UNAVAILABLE", message: "No hardware depth camera", details: nil))
        }
        return
      }

      // Select highest-resolution 4:3 photo format with depth delivery support.
      let depthFormats = device.formats.filter { !$0.supportedDepthDataFormats.isEmpty }
      let bestFormat = depthFormats.max { a, b in
        let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription)
        let db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
        let ra = Double(da.width) / max(1.0, Double(da.height))
        let rb = Double(db.width) / max(1.0, Double(db.height))
        let a43 = abs(ra - (4.0 / 3.0)) < 0.06
        let b43 = abs(rb - (4.0 / 3.0)) < 0.06
        if a43 != b43 { return !a43 }
        return Int64(da.width) * Int64(da.height) < Int64(db.width) * Int64(db.height)
      }

      let captureSession = AVCaptureSession()
      captureSession.beginConfiguration()
      captureSession.sessionPreset = .inputPriority

      guard let input = try? AVCaptureDeviceInput(device: device),
            captureSession.canAddInput(input) else {
        captureSession.commitConfiguration()
        DispatchQueue.main.async {
          result(FlutterError(code: "INPUT_FAILED", message: "Cannot attach depth camera input", details: nil))
        }
        return
      }
      captureSession.addInput(input)

      let output = AVCapturePhotoOutput()
      guard captureSession.canAddOutput(output) else {
        captureSession.commitConfiguration()
        DispatchQueue.main.async {
          result(FlutterError(code: "OUTPUT_FAILED", message: "Cannot attach depth photo output", details: nil))
        }
        return
      }
      captureSession.addOutput(output)

      do {
        try device.lockForConfiguration()
        if let best = bestFormat {
          device.activeFormat = best
          let dispFormats = best.supportedDepthDataFormats.filter { fmt in
            let sub = CMFormatDescriptionGetMediaSubType(fmt.formatDescription)
            return sub == kCVPixelFormatType_DisparityFloat32
              || sub == kCVPixelFormatType_DisparityFloat16
          }
          let candidates = dispFormats.isEmpty ? best.supportedDepthDataFormats : dispFormats
          if let bestDepth = candidates.max(by: { a, b in
            let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription)
            let db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            return Int64(da.width) * Int64(da.height) < Int64(db.width) * Int64(db.height)
          }) {
            device.activeDepthDataFormat = bestDepth
          }
        }

        // Map Flutter's 1x wide zoom onto virtual multi-camera wide lens factor.
        var targetZoom = CGFloat(max(1.0, zoom))
        if device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera,
           let wideFactor = device.virtualDeviceSwitchOverVideoZoomFactors.first {
          targetZoom *= CGFloat(truncating: wideFactor)
        }
        let clampedZoom = max(
          device.minAvailableVideoZoomFactor,
          min(device.maxAvailableVideoZoomFactor, targetZoom)
        )
        device.videoZoomFactor = clampedZoom

        let clampedEv = Float(
          max(Double(device.minExposureTargetBias), min(Double(device.maxExposureTargetBias), exposureOffset))
        )
        device.setExposureTargetBias(clampedEv, completionHandler: nil)

        if let fx = focusX, let fy = focusY {
          let ux = max(0.0, min(1.0, fx))
          let uy = max(0.0, min(1.0, fy))
          let angle = Int(self.currentVideoRotationAngle())
          let sensorPoint: CGPoint
          switch (angle, isFront) {
          case (270, false): sensorPoint = CGPoint(x: 1.0 - uy, y: ux)
          case (270, true):  sensorPoint = CGPoint(x: 1.0 - uy, y: 1.0 - ux)
          case (0, false):   sensorPoint = CGPoint(x: ux, y: uy)
          case (0, true):    sensorPoint = CGPoint(x: 1.0 - ux, y: uy)
          case (180, false): sensorPoint = CGPoint(x: 1.0 - ux, y: 1.0 - uy)
          case (180, true):  sensorPoint = CGPoint(x: ux, y: 1.0 - uy)
          case (_, true):    sensorPoint = CGPoint(x: uy, y: ux)
          default:           sensorPoint = CGPoint(x: uy, y: 1.0 - ux)
          }
          if device.isFocusPointOfInterestSupported {
            device.focusPointOfInterest = sensorPoint
            if device.isFocusModeSupported(.autoFocus) {
              device.focusMode = .autoFocus
            }
          }
          if device.isExposurePointOfInterestSupported {
            device.exposurePointOfInterest = sensorPoint
            if device.isExposureModeSupported(.continuousAutoExposure) {
              device.exposureMode = .continuousAutoExposure
            }
          }
        }
        device.unlockForConfiguration()
      } catch {
        captureSession.commitConfiguration()
        DispatchQueue.main.async {
          result(FlutterError(code: "CONFIG_FAILED", message: error.localizedDescription, details: nil))
        }
        return
      }

      if output.isDepthDataDeliverySupported {
        output.isDepthDataDeliveryEnabled = true
      } else {
        captureSession.commitConfiguration()
        DispatchQueue.main.async {
          result(FlutterError(code: "DEPTH_UNAVAILABLE", message: "Depth delivery unsupported for format", details: nil))
        }
        return
      }
      captureSession.commitConfiguration()

      if let conn = output.connection(with: .video) {
        let angle = self.currentVideoRotationAngle()
        if #available(iOS 17.0, *), conn.isVideoRotationAngleSupported(angle) {
          conn.videoRotationAngle = angle
        } else if conn.isVideoOrientationSupported {
          conn.videoOrientation = self.videoOrientation(forAngle: angle)
        }
        if isFront && conn.isVideoMirroringSupported {
          conn.isVideoMirrored = true
        }
      }

      self.session = captureSession
      self.photoOutput = output
      self.activeResult = result
      self.activeOutputPath = outputPath
      self.activeDepthOutputPath = depthOutputPath
      self.activeIsFront = isFront

      captureSession.startRunning()

      let timeout = DispatchWorkItem { [weak self] in
        self?.finish(payload: nil, error: FlutterError(code: "DEPTH_TIMEOUT", message: "Depth capture timed out", details: nil))
      }
      self.timeoutWorkItem = timeout
      self.sessionQueue.asyncAfter(deadline: .now() + 5.0, execute: timeout)

      // Wait for AF/AE/LiDAR depth maps to settle (up to ~1.0s max) before firing shutter.
      func fireWhenSettled(attempt: Int) {
        guard self.activeResult != nil, let activeOutput = self.photoOutput else { return }
        if attempt < 9 && (device.isAdjustingFocus || device.isAdjustingExposure) {
          self.sessionQueue.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard self != nil else { return }
            fireWhenSettled(attempt: attempt + 1)
          }
          return
        }
        let settings: AVCapturePhotoSettings
        if activeOutput.availablePhotoCodecTypes.contains(.hevc) {
          settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
        } else {
          settings = AVCapturePhotoSettings()
        }
        settings.isDepthDataDeliveryEnabled = true
        settings.embedsDepthDataInPhoto = true
        settings.isDepthDataFiltered = true

        let desiredFlash: AVCaptureDevice.FlashMode = {
          switch flashModeRaw {
          case "always": return .on
          case "auto": return .auto
          default: return .off
          }
        }()
        if activeOutput.supportedFlashModes.contains(desiredFlash) {
          settings.flashMode = desiredFlash
        }
        activeOutput.capturePhoto(with: settings, delegate: self)
      }

      self.sessionQueue.asyncAfter(deadline: .now() + 0.30) { [weak self] in
        guard self != nil else { return }
        fireWhenSettled(attempt: 0)
      }
    }
  }

  private func currentVideoRotationAngle() -> CGFloat {
    let live = UIDevice.current.orientation
    let effective: UIDeviceOrientation =
      (live == .portrait || live == .portraitUpsideDown
        || live == .landscapeLeft || live == .landscapeRight)
      ? live
      : fallbackOrientation
    switch effective {
    case .portrait: return 90
    case .landscapeLeft: return 0
    case .landscapeRight: return 180
    case .portraitUpsideDown: return 270
    default: return 90
    }
  }

  private func videoOrientation(forAngle angle: CGFloat) -> AVCaptureVideoOrientation {
    switch Int(angle) {
    case 0: return .landscapeRight
    case 180: return .landscapeLeft
    case 270: return .portraitUpsideDown
    default: return .portrait
    }
  }

  private func finish(payload: [String: Any]?, error: FlutterError?) {
    timeoutWorkItem?.cancel()
    timeoutWorkItem = nil
    let callback = activeResult
    activeResult = nil
    let activeSession = session
    session = nil
    photoOutput = nil
    activeSession?.stopRunning()

    guard let callback = callback else { return }
    DispatchQueue.main.async {
      if let error = error {
        callback(error)
      } else {
        callback(payload)
      }
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishProcessingPhoto photo: AVCapturePhoto,
    error: Error?
  ) {
    sessionQueue.async { [weak self] in
      guard let self = self else { return }
      if let error = error {
        self.finish(
          payload: nil,
          error: FlutterError(code: "CAPTURE_FAILED", message: error.localizedDescription, details: nil)
        )
        return
      }
      guard let fileData = photo.fileDataRepresentation() else {
        self.finish(
          payload: nil,
          error: FlutterError(code: "EMPTY_PHOTO", message: "No photo data returned", details: nil)
        )
        return
      }

      let photoURL = URL(fileURLWithPath: self.activeOutputPath)
      do {
        try? FileManager.default.removeItem(at: photoURL)
        try fileData.write(to: photoURL, options: .atomic)
      } catch {
        self.finish(
          payload: nil,
          error: FlutterError(code: "WRITE_FAILED", message: error.localizedDescription, details: nil)
        )
        return
      }

      var hasDepth = false
      if let rawDepth = photo.depthData {
        let converted = rawDepth.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat32)
        let exifRaw = (photo.metadata[kCGImagePropertyOrientation as String] as? UInt32) ?? 1
        let cgOrient = CGImagePropertyOrientation(rawValue: exifRaw) ?? .up
        let aligned = converted.applyingExifOrientation(cgOrient)
        let pb = aligned.depthDataMap

        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let w = CVPixelBufferGetWidth(pb)
        let h = CVPixelBufferGetHeight(pb)
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        if w >= 16, h >= 16, let base = CVPixelBufferGetBaseAddress(pb) {
          var outData = Data(capacity: 8 + w * h * 4)
          var wu = UInt32(w)
          var hu = UInt32(h)
          withUnsafeBytes(of: &wu) { outData.append(contentsOf: $0) }
          withUnsafeBytes(of: &hu) { outData.append(contentsOf: $0) }
          for y in 0..<h {
            let rowPtr = base.advanced(by: y * bpr)
            outData.append(rowPtr.assumingMemoryBound(to: UInt8.self), count: w * 4)
          }
          let depthURL = URL(fileURLWithPath: self.activeDepthOutputPath)
          try? FileManager.default.removeItem(at: depthURL)
          if (try? outData.write(to: depthURL, options: .atomic)) != nil {
            hasDepth = true
          }
        }
      }

      self.finish(
        payload: [
          "sourcePath": self.activeOutputPath,
          "depthPath": hasDepth ? self.activeDepthOutputPath : "",
          "hasDepth": hasDepth,
        ],
        error: nil
      )
    }
  }
}
