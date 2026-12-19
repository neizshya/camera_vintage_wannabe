import AVFoundation
import CoreImage
import CoreLocation
import Flutter
import ImageIO
import UIKit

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

    let channel = FlutterMethodChannel(
      name: "com.neizshya.vintagecamera/metadata",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.metadataHandler.handle(call: call, result: result)
    }
  }
}

/// Handles CoreLocation geotagging, lossless ImageIO EXIF/GPS photo injection,
/// and GPU-accelerated AVFoundation + CoreImage vintage video rendering.
private final class PhotoMetadataHandler: NSObject, CLLocationManagerDelegate {
  private let locationManager = CLLocationManager()
  private var latestLocation: CLLocation?

  override init() {
    super.init()
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    locationManager.distanceFilter = 20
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

    case "renderVintageVideo":
      guard let args = call.arguments as? [String: Any],
            let sourcePath = args["sourcePath"] as? String,
            let outputPath = args["outputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing video paths", details: nil))
        return
      }
      renderVintageVideo(sourcePath: sourcePath, outputPath: outputPath, args: args, result: result)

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

    let capturedDate: Date
    if let millis = args["capturedAtMillis"] as? Int64 {
      capturedDate = Date(timeIntervalSince1970: TimeInterval(millis) / 1000.0)
    } else if let millisInt = args["capturedAtMillis"] as? Int {
      capturedDate = Date(timeIntervalSince1970: TimeInterval(millisInt) / 1000.0)
    } else {
      capturedDate = Date()
    }

    var exposureTime: Double = 1.0 / 125.0
    if let rawPath = rawSourcePath,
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
      kCGImagePropertyExifExposureBiasValue: 0.0,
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
    let halationStrength = (args["halationStrength"] as? Double) ?? 0.0
    let chromaBleedIntensity = (args["chromaBleedIntensity"] as? Double) ?? 0.0
    let tapeGlitchIntensity = (args["tapeGlitchIntensity"] as? Double) ?? 0.0
    let useSonyOsd = (args["useSonyOsd"] as? Bool) ?? false
    let portraitAspectRatio = (args["portraitAspectRatio"] as? Double) ?? 0.75
    let targetShortEdge = CGFloat((args["targetShortEdge"] as? Int) ?? 1080)
    let targetFps = max(15, min(60, (args["targetFps"] as? Int) ?? 30))
    let showDateStamp = (args["showDateStamp"] as? Bool) ?? false
    let dateStampText = (args["dateStampText"] as? String) ?? ""
    let sonyOsdDateTime = (args["sonyOsdDateTime"] as? String) ?? dateStampText
    let cameraMake = (args["cameraMake"] as? String) ?? "Vintage"
    let cameraModel = (args["cameraModel"] as? String) ?? "Camcorder"
    let lensModel = (args["lensModel"] as? String) ?? "Standard"
    let filmName = (args["filmName"] as? String) ?? "Hi8 Tape"

    // Compute oriented video dimensions & target cropped render size (even pixel sizes)
    let transformedSize = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
    let orientedW = abs(transformedSize.width)
    let orientedH = abs(transformedSize.height)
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
    let dateOverlay: CIImage?
    if useSonyOsd {
      dateOverlay = makeSonyOsdOverlay(
        size: outputRect.size,
        dateTimeText: showDateStamp ? sonyOsdDateTime : nil
      )
    } else if showDateStamp && !dateStampText.isEmpty {
      dateOverlay = makeDateStampOverlay(size: outputRect.size, text: dateStampText)
    } else {
      dateOverlay = nil
    }

    let composition = AVMutableVideoComposition(asset: asset) { request in
      let src = request.sourceImage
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

      // 1B. Analog 400 TVL Softness & subtle analog video edge enhancement (Hi8 / VHS)
      if softness > 0.14,
         let blur = CIFilter(name: "CIGaussianBlur") {
        let blurRadius = max(0.7, min(2.2, softness * 2.6 * Double(outW / 1080.0)))
        blur.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        blur.setValue(blurRadius, forKey: kCIInputRadiusKey)
        if let softOut = blur.outputImage?.cropped(to: outputRect) {
          image = softOut
        }
        if chromaBleedIntensity > 0.10,
           let unsharp = CIFilter(name: "CIUnsharpMask") {
          unsharp.setValue(image, forKey: kCIInputImageKey)
          unsharp.setValue(2.2, forKey: kCIInputRadiusKey)
          unsharp.setValue(0.28, forKey: kCIInputIntensityKey)
          if let edged = unsharp.outputImage?.cropped(to: outputRect) {
            image = edged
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

      // 1D. CCD Highlight Blooming / Halation (streetlights, sunlight, screens)
      if halationStrength > 0.08,
         let bloom = CIFilter(name: "CIBloom") {
        bloom.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        bloom.setValue(max(8.0, outW * 0.014), forKey: kCIInputRadiusKey)
        bloom.setValue(min(0.85, halationStrength * 1.15), forKey: kCIInputIntensityKey)
        if let bloomed = bloom.outputImage?.cropped(to: outputRect) {
          image = bloomed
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

      // 6. Animated Film Grain or Dynamic Low-Light Chroma Noise (Hi8 / VHS)
      let t = request.compositionTime.seconds
      if grainIntensity > 0.03,
         let noiseGen = CIFilter(name: "CIRandomGenerator")?.outputImage,
         let alphaAdjust = CIFilter(name: "CIColorMatrix"),
         let grainBlend = CIFilter(name: "CISoftLightBlendMode") {
        let shiftX = CGFloat((t * 317.0).truncatingRemainder(dividingBy: 500.0))
        let shiftY = CGFloat((t * 193.0).truncatingRemainder(dividingBy: 500.0))
        let movedNoise = noiseGen
          .transformed(by: CGAffineTransform(translationX: shiftX, y: shiftY))
          .cropped(to: outputRect)

        let grainAlpha = min(0.28, grainIntensity * 0.34)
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

      // 7. Pre-rendered Light Leak, 480i Interlaced Scanlines (alternating fields), & OSD/Date Stamp
      if let leak = lightLeakOverlay {
        image = leak.composited(over: image).cropped(to: outputRect)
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
