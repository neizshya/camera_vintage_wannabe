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

/// Handles CoreLocation geotagging and lossless ImageIO EXIF/TIFF/GPS metadata
/// injection so iOS Photos displays vintage camera, lens, ISO, and map location.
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

    // Preserve real shutter exposure time from the original iPhone capture if available.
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

    // 1. TIFF Dictionary -> populates "Camera information" in Apple Photos
    let tiffDict: [CFString: Any] = [
      kCGImagePropertyTIFFMake: cameraMake,
      kCGImagePropertyTIFFModel: cameraModel,
      kCGImagePropertyTIFFSoftware: "Vintage Camera (VC)",
      kCGImagePropertyTIFFDateTime: exifDateString,
      kCGImagePropertyTIFFImageDescription: caption,
    ]
    metadata[kCGImagePropertyTIFFDictionary] = tiffDict

    // 2. EXIF Dictionary -> populates "Lens information", ISO, Focal, Aperture, Shutter
    let exifDict: [CFString: Any] = [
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
    metadata[kCGImagePropertyExifDictionary] = exifDict

    // 3. IPTC Caption -> automatically populates Caption in Apple Photos
    let iptcDict: [CFString: Any] = [
      kCGImagePropertyIPTCCaptionAbstract: caption,
    ]
    metadata[kCGImagePropertyIPTCDictionary] = iptcDict

    // 4. GPS Dictionary -> populates Location map pin in Apple Photos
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

    // Lossless metadata copy into temp file then atomic replace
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
}
