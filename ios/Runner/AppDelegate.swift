import UserNotifications
import Flutter
import UIKit
import Network
import Vision
import BackgroundTasks
import LocalAuthentication
import UniformTypeIdentifiers
import Photos
import AVFoundation
import ImageIO
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let movie = MemoryMovie()
  private var memoryChannel: FlutterMethodChannel?
  private var tappedMemory: String?
  private let reminderID = "kcv.memory.daily"
  override func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
    if response.notification.request.identifier.hasPrefix(reminderID + ".") {
      tappedMemory = response.notification.request.content.userInfo["token"] as? String
      memoryChannel?.invokeMethod("tap", arguments: nil)
      completionHandler()
    } else {
      super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
    }
  }
  private let testID = "kcv.memory.test"
  private var checkingReminder: Bool { ProcessInfo.processInfo.environment["KCV_NOTIFY_CHECK"] == "1" }
  private func reportReminder(_ message: String) {
    guard checkingReminder else { return }
    let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("kcv-notify-check.txt")
    try? message.write(to: file, atomically: true, encoding: .utf8)
  }
  override func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    let id = notification.request.identifier
    if id == testID || id.hasPrefix(reminderID + ".") {
      if id == testID { reportReminder("foreground received; banner requested") }
      if #available(iOS 14.0, *) { completionHandler([.banner, .list, .sound]) }
      else { completionHandler([.alert, .sound]) }
    } else {
      super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
    }
  }
  private func sendTest(_ center: UNUserNotificationCenter, done: @escaping (Bool) -> Void) {
    let content = UNMutableNotificationContent()
    content.title = "KCT Vault"
    content.body = "Thông báo thử · Nhắc kỷ niệm đã hoạt động."
    content.sound = .default
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
    center.add(UNNotificationRequest(identifier: testID, content: content, trigger: trigger)) { error in
      DispatchQueue.main.async { done(error == nil) }
    }
  }
  private func installMemories(_ registrar: FlutterPluginRegistrar) {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    if checkingReminder {
      DispatchQueue.main.asyncAfter(deadline: .now()+2) {
        self.reportReminder("waiting for iOS permission")
        center.requestAuthorization(options:[.alert,.sound]) { allowed, _ in
          guard allowed else { self.reportReminder("permission denied"); return }
          self.sendTest(center) { ok in
            self.reportReminder(ok ? "test scheduled" : "schedule failed")
            DispatchQueue.main.asyncAfter(deadline:.now()+9) {
              center.getDeliveredNotifications { items in
                if items.contains(where: { $0.request.identifier == self.testID }) {
                  self.reportReminder("iOS delivered test")
                }
              }
            }
          }
        }
      }
    }
    let channel = FlutterMethodChannel(name:"kcv/memories",binaryMessenger:registrar.messenger())
    memoryChannel = channel
    channel.setMethodCallHandler { [weak self] call, reply in
      guard let self else { reply(nil); return }
      switch call.method {
      case "render": self.movie.render(call, reply:reply, picker:self.keyFiles, channel:self.memoryChannel)
      case "abort": self.movie.cancel();reply(true)
      case "tap":
        reply(self.tappedMemory)
        self.tappedMemory = nil
      case "test":
        self.sendTest(center) { reply($0) }
      case "status":
        center.getNotificationSettings { settings in
          let result = settings.authorizationStatus == .notDetermined ? "new" : settings.authorizationStatus == .denied ? "denied" : "allowed"
          DispatchQueue.main.async { reply(result) }
        }
      case "next":
        center.getPendingNotificationRequests { requests in
          let first = requests.filter { $0.identifier.hasPrefix(self.reminderID + ".") }.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.min()
          DispatchQueue.main.async { reply(first.map { Int($0.timeIntervalSince1970 * 1000) }) }
        }
      case "permission":
        center.requestAuthorization(options:[.alert, .sound]) { allowed, _ in
          DispatchQueue.main.async { reply(allowed) }
        }
      case "cancel":
        let ids = (0..<7).map { self.reminderID + "." + String($0) }
        center.removePendingNotificationRequests(withIdentifiers:ids)
        if call.arguments as? Bool != false { center.removeDeliveredNotifications(withIdentifiers:ids) }
        reply(true)
      case "schedule":
        guard let data = call.arguments as? [String:Any], let token = data["token"] as? String,
              let slot = data["slot"] as? Int, (0..<7).contains(slot), let hour = data["hour"] as? Int, (9..<20).contains(hour),
              let year = data["year"] as? Int, let month = data["month"] as? Int, let day = data["day"] as? Int else {reply(false); return}
        let content = UNMutableNotificationContent()
        content.title = "KCT Vault"
        content.body = "Bạn có một kỷ niệm để xem lại."
        content.sound = .default
        content.userInfo = ["token":token]
        let parts = DateComponents(year:year,month:month,day:day,hour:hour,minute:0)
        let trigger = UNCalendarNotificationTrigger(dateMatching:parts,repeats:false)
        guard trigger.nextTriggerDate() != nil else { reply(false); return }
        center.add(UNNotificationRequest(identifier:self.reminderID + "." + String(slot),content:content,trigger:trigger)) { error in
          DispatchQueue.main.async {reply(error == nil)}
        }
      default: reply(FlutterMethodNotImplemented)
      }
    }
  }
  private let takeout = TakeoutDocuments()
  private let keyFiles = KeyDocuments()
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let fm = FileManager.default
    if let leftovers = try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil) {
      for file in leftovers where file.lastPathComponent.hasPrefix("kcv-movie-") || file.lastPathComponent.hasPrefix("kcv-takeout-") || file.lastPathComponent.hasPrefix("kcv-google-") {
        try? fm.removeItem(at: file)
      }
    }
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
      AppDelegate.installConditions(registry)
      if let registrar = registry.registrar(forPlugin: "KCVBackgroundMedia") {
        let docs = TakeoutDocuments()
        FlutterMethodChannel(name: "kcv/takeout", binaryMessenger: registrar.messenger())
          .setMethodCallHandler(docs.handle)
        FlutterMethodChannel(name: "kcv/photos", binaryMessenger: registrar.messenger())
          .setMethodCallHandler { call, reply in
            if !AppDelegate.preview(call, reply) { reply(FlutterMethodNotImplemented) }
          }
      }
    }
    WorkmanagerPlugin.registerBGProcessingTask(withIdentifier: AppDelegate.processing)
    WorkmanagerPlugin.registerPeriodicTask(withIdentifier: "com.example.kctVault.backup", earliestBeginInSeconds: 900)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                            completionHandler: @escaping () -> Void) {
    if identifier == VaultUploads.identifier {
      VaultUploads.shared.reconnect(completionHandler)
    } else {
      super.application(application, handleEventsForBackgroundURLSession: identifier, completionHandler: completionHandler)
    }
  }

  private static func preview(_ call: FlutterMethodCall, _ reply: @escaping FlutterResult) -> Bool {
        if call.method == "filePreview", let args = call.arguments as? [String: String],
           let path = args["path"], path.hasPrefix(NSTemporaryDirectory()) {
          DispatchQueue.global(qos: .utility).async {
            let url = URL(fileURLWithPath: path)
            var image: CGImage?
            if args["type"] == "video" {
              let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
              generator.appliesPreferredTrackTransform = true
              generator.maximumSize = CGSize(width: 360, height: 360)
              image = try? generator.copyCGImage(at: .zero, actualTime: nil)
            } else if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
              image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 360
              ] as CFDictionary)
            }
            let data = image.flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.82) }
            DispatchQueue.main.async { reply(data.map { FlutterStandardTypedData(bytes: $0) }) }
          }
          return true
        }
    return false
  }

  private static let processing = "com.example.kctVault.processing"
  private static var lease: UIBackgroundTaskIdentifier = .invalid
  private static func endLease() {
    if lease != .invalid {
      let id = lease
      lease = .invalid
      UIApplication.shared.endBackgroundTask(id)
    }
  }

  private static func classify(_ input: Data) throws -> [String: Double] {
              let request = VNClassifyImageRequest()
              request.preferBackgroundProcessing = true
              try VNImageRequestHandler(data:input,options:[:]).perform([request])
              let observations = request.results as? [VNClassificationObservation] ?? []
              var scores = [String:Double]()
              for obs in observations where obs.confidence >= 0.45 {
                scores[obs.identifier] = Double(obs.confidence)
              }
    return scores
  }

  // The feature print ranks visual similarity of crops only. A person link is
  // never inferred from a score. The user must confirm each link.
  private static func faceCandidates(_ input: Data) throws -> [[String:Any]] {
    guard let image = UIImage(data: input)?.cgImage else { throw CocoaError(.fileReadCorruptFile) }
    let request = VNDetectFaceCaptureQualityRequest()
    try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
    let width = CGFloat(image.width), height = CGFloat(image.height)
    var output = [[String:Any]]()
    for face in (request.results as? [VNFaceObservation] ?? []) {
      guard let quality = face.faceCaptureQuality, quality >= 0.35,
            abs(face.yaw?.doubleValue ?? 0) < 0.85 else { continue }
      let b = face.boundingBox
      let side = max(b.width * width, b.height * height) * 1.15
      guard side >= 48 else { continue }
      let rect = CGRect(x: b.midX * width - side / 2, y: (1 - b.midY) * height - side / 2,
                        width: side, height: side).integral
      guard let crop = image.cropping(to: rect) else { continue }
      let feature = VNGenerateImageFeaturePrintRequest()
      feature.imageCropAndScaleOption = .scaleFill
      try VNImageRequestHandler(cgImage: crop, options: [:]).perform([feature])
      guard let print = feature.results?.first as? VNFeaturePrintObservation,
            print.elementType == .float, print.data.count == print.elementCount * 4 else { continue }
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      format.opaque = true
      let preview = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: format)
        .jpegData(withCompressionQuality: 0.84) { _ in
          UIImage(cgImage: crop).draw(in: CGRect(x: 0, y: 0, width: 96, height: 96))
        }
      output.append(["image":FlutterStandardTypedData(bytes: preview),
                     "vector":FlutterStandardTypedData(bytes: print.data),
                     "revision":feature.revision])
    }
    return output
  }

  private static let visionQueue = DispatchQueue(label: "kcv.vision", qos: .utility)
  private static func visionPauseReason() -> String {
        let info = ProcessInfo.processInfo
        let battery = UIDevice.current
        let old = battery.isBatteryMonitoringEnabled
        battery.isBatteryMonitoringEnabled = true
        let low = battery.batteryState == .unplugged && battery.batteryLevel >= 0 && battery.batteryLevel < 0.15
        let charging = battery.batteryState == .charging || battery.batteryState == .full
        battery.isBatteryMonitoringEnabled = old
        let hot = info.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        let deferred = info.isLowPowerModeEnabled && !charging && UIApplication.shared.applicationState == .background
        let reason = hot ? "thermal" : low ? "battery" : deferred ? "background" : ""
        return reason
  }
  private static func installConditions(_ registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "KCVConditions") else { return }
    FlutterMethodChannel(name: "kcv/vision", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, reply in
        let reason = AppDelegate.visionPauseReason()
        let paused = !reason.isEmpty
        if call.method == "status" {
          reply(["paused":paused, "reason":reason, "revision":VNClassifyImageRequest.defaultRevision]); return
        }
        if call.method == "protect", let path = call.arguments as? String {
          var folder = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
          guard let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                folder.deletingLastPathComponent().resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().path,
                folder.lastPathComponent.hasPrefix("people-") else { reply(false); return }
          do {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: path)
            reply(true)
          } catch { reply(false) }
          return
        }
        if call.method == "ocr" {
          guard !paused, let input = call.arguments as? FlutterStandardTypedData else { reply(nil); return }
          visionQueue.async {
            autoreleasepool {
              let request = VNRecognizeTextRequest()
              request.recognitionLevel = .accurate
              if #available(iOS 16.0, *) { request.automaticallyDetectsLanguage = true }
              do {
                try VNImageRequestHandler(data: input.data, options: [:]).perform([request])
                let text = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                DispatchQueue.main.async { reply(text ?? "") }
              } catch { DispatchQueue.main.async { reply(nil) } }
            }
          }
          return
        }
        if call.method == "faces" {
          guard !paused, let input = call.arguments as? FlutterStandardTypedData else { reply(nil); return }
          visionQueue.async {
            autoreleasepool {
              let faces = try? faceCandidates(input.data)
              DispatchQueue.main.async { reply(faces) }
            }
          }
          return
        }
        guard !paused, call.method == "classify", let input = call.arguments as? FlutterStandardTypedData else { reply(nil); return }
        visionQueue.async {
          autoreleasepool {
            do {
              let scores = try classify(input.data)
              DispatchQueue.main.async { reply(scores) }
            } catch { DispatchQueue.main.async { reply(nil) } }
          }
        }
      }
    FlutterMethodChannel(name: "kcv/upload", binaryMessenger: registrar.messenger())
      .setMethodCallHandler(VaultUploads.shared.handle)
    FlutterMethodChannel(name: "kcv/conditions", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, reply in
        switch call.method {
        case "begin":
          if lease == .invalid {
            lease = UIApplication.shared.beginBackgroundTask(withName: "KCT Vault upload") {
              endLease()
            }
          }
          reply(nil); return
        case "end":
          endLease(); reply(nil); return
        case "schedule":
          let power = call.arguments as? Bool ?? false
          BGTaskScheduler.shared.getPendingTaskRequests { requests in
            if let request = requests.first(where: { $0.identifier == processing }) as? BGProcessingTaskRequest,
               request.requiresExternalPower == power {
              DispatchQueue.main.async { reply(true) }; return
            }
            let request = BGProcessingTaskRequest(identifier: processing)
            request.requiresNetworkConnectivity = true
            request.requiresExternalPower = power
            do {
              try BGTaskScheduler.shared.submit(request)
              DispatchQueue.main.async { reply(true) }
            } catch {
              DispatchQueue.main.async { reply(false) }
            }
          }
          return
        case "status":
          let enabled = UIApplication.shared.backgroundRefreshStatus == .available
          BGTaskScheduler.shared.getPendingTaskRequests { requests in
            let pending = requests.contains(where: { $0.identifier == processing })
            let refresh = requests.contains(where: { $0.identifier == "com.example.kctVault.backup" })
            if let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
              let report = "refreshAllowed=\(enabled) processingScheduled=\(pending) refreshScheduled=\(refresh)"
              try? report.write(to: folder.appendingPathComponent("kcv-scheduler.txt"), atomically: true, encoding: .utf8)
            }
            DispatchQueue.main.async { reply(["enabled":enabled, "pending":pending]) }
          }
          return
        case "cancel":
          BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: processing)
          reply(nil); return
        default: break
        }
        if call.method == "cache" {
          reply(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.path)
          return
        }
        guard call.method == "check" else { reply(FlutterMethodNotImplemented); return }
        let monitor = NWPathMonitor()
        var finished = false
        func finish(_ wifi: Bool) {
          guard !finished else { return }
          finished = true
          monitor.cancel()
          let device = UIDevice.current
          let old = device.isBatteryMonitoringEnabled
          device.isBatteryMonitoringEnabled = true
          let state = device.batteryState
          device.isBatteryMonitoringEnabled = old
          reply(["wifi": wifi, "power": state == .charging || state == .full])
        }
        monitor.pathUpdateHandler = { path in
          finish(path.status == .satisfied && path.usesInterfaceType(.wifi) && !path.isExpensive)
        }
        monitor.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { finish(false) }
      }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    AppDelegate.installConditions(engineBridge.pluginRegistry)
    // Optional on-device smoke test uses only the bundled icon, never Photos.
    if ProcessInfo.processInfo.environment["KCV_VISION_SMOKE"] == "1" {
      let pause = AppDelegate.visionPauseReason()
      let power = ProcessInfo.processInfo.isLowPowerModeEnabled
      AppDelegate.visionQueue.async {
        guard let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let destination = folder.appendingPathComponent("kcv-vision-smoke.txt")
        do {
          guard pause.isEmpty else {
            try "Paused \(pause)".write(to:destination,atomically:true,encoding:.utf8)
            return
          }
          let icon = Bundle.main.bundleURL.appendingPathComponent("KCTVault60x60@2x.png")
          _ = try AppDelegate.classify(Data(contentsOf: icon))
          _ = try AppDelegate.faceCandidates(Data(contentsOf: icon))
          try "Vision + face detection OK, lowPower=\(power), revision \(VNClassifyImageRequest.defaultRevision)".write(to: destination, atomically: true, encoding: .utf8)
        } catch {
          try? "Vision check failed".write(to: destination, atomically: true, encoding: .utf8)
        }
      }
    }
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "KCVPhotoSafety") else { return }
    installMemories(registrar)
    if ProcessInfo.processInfo.environment["KCV_MOVIE_CHECK"] == "1",
       let image = try? Data(contentsOf:Bundle.main.bundleURL.appendingPathComponent("KCTVault60x60@2x.png")) {
      // Codec self-test only. Never read Photos or open the Files picker.
      let raw = FlutterStandardTypedData(bytes:image)
      movie.render(FlutterMethodCall(methodName:"render",arguments:["seconds":2,"images":[raw,raw]]),reply:{ _ in },picker:keyFiles,channel:nil,smoke:true)
    }
    FlutterMethodChannel(name: "kcv/takeout", binaryMessenger: registrar.messenger())
      .setMethodCallHandler(takeout.handle)
    FlutterMethodChannel(name: "kcv/keys", binaryMessenger: registrar.messenger())
      .setMethodCallHandler(keyFiles.handle)
    FlutterMethodChannel(name: "kcv/photos", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, reply in
        if call.method == "preview", let args = call.arguments as? [String: Any],
           let seconds = args["seconds"] as? Int, let name = args["name"] as? String {
          guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized ||
                PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited else { reply(nil); return }
          DispatchQueue.global(qos: .userInitiated).async {
            let options = PHFetchOptions()
            let date = Date(timeIntervalSince1970: TimeInterval(seconds))
            options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@",
              date.addingTimeInterval(-1) as NSDate, date.addingTimeInterval(2) as NSDate)
            let assets = PHAsset.fetchAssets(with: options)
            var matches = [PHAsset]()
            assets.enumerateObjects { asset, _, _ in
              if PHAssetResource.assetResources(for: asset).contains(where: { $0.originalFilename == name }) {
                matches.append(asset)
              }
            }
            guard matches.count == 1 else { DispatchQueue.main.async { reply(nil) }; return }
            let asset = matches[0]
            DispatchQueue.main.async { reply(asset.localIdentifier) }
          }
          return
        }
        if AppDelegate.preview(call, reply) { return }
        guard call.method == "safe", let args = call.arguments as? [String: String],
              let id = args["id"],
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
              asset.canPerform(.delete), asset.burstIdentifier == nil,
              asset.sourceType == .typeUserLibrary else { reply(false); return }
        let kinds = PHAssetResource.assetResources(for: asset).map { $0.type }
        switch args["type"] {
        case "live": reply(kinds.count == 2 && kinds.contains(.photo) && kinds.contains(.pairedVideo))
        case "video": reply(kinds == [.video])
        case "image": reply(kinds == [.photo])
        default: reply(false)
        }
      }
  }
}

private final class KeyDocuments: NSObject, UIDocumentPickerDelegate {
  private var pending: FlutterResult?
  private var folder: URL?
  func exportMovie(_ url:URL, reply:@escaping FlutterResult) {
    guard pending == nil, authentication == nil,
      let scene = UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}).first(where:{$0.activationState == .foregroundActive}),
      var host = scene.windows.first(where:{$0.isKeyWindow})?.rootViewController else {
        try? FileManager.default.removeItem(at:url.deletingLastPathComponent());reply(false);return
    }
    while let child = host.presentedViewController {host = child}
    let picker = UIDocumentPickerViewController(forExporting:[url],asCopy:true)
    folder = url.deletingLastPathComponent()
    pending = reply
    picker.delegate = self
    host.present(picker,animated:true)
  }
  private var authentication: LAContext?

  func handle(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
    guard pending == nil, authentication == nil else {
      reply(FlutterError(code: "busy", message: nil, details: nil)); return
    }
    if call.method == "googleClient" {
      let bundle = Bundle.main
      guard bundle.bundleIdentifier == "com.example.kctVault",
            let client = bundle.object(forInfoDictionaryKey: "GIDClientID") as? String,
            !client.isEmpty,
            let types = bundle.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]],
            types.contains(where: { ($0["CFBundleURLSchemes"] as? [String])?.contains(
              client.components(separatedBy: ".").reversed().joined(separator: ".")) == true })
      else { reply(nil); return }
      reply(client)
      return
    }
    if call.method == "canLock" {
      reply(LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil))
      return
    }
    if call.method == "authenticate" || call.method == "unlockVault" {
      let context = LAContext()
      authentication = context
      context.evaluatePolicy(.deviceOwnerAuthentication,
        localizedReason: call.method == "unlockVault" ? "Xác thực để truy cập KCT Vault" : "Bảo vệ khóa khôi phục KCT Vault") { [weak self] ok, _ in
        DispatchQueue.main.async {
          self?.authentication = nil
          reply(ok)
        }
      }
      return
    }
    guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
          var host = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
      reply(FlutterError(code: "window", message: nil, details: nil)); return
    }
    while let next = host.presentedViewController { host = next }
    let picker: UIDocumentPickerViewController
    if let payload = call.arguments as? FlutterStandardTypedData,
       (call.method == "export" && payload.data.count == 89) ||
       (call.method == "exportV2" && (100...8192).contains(payload.data.count)) {
      let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      let ext = call.method == "exportV2" ? "kcv2" : "kcvkey"
      let url = dir.appendingPathComponent("KCT-Vault-\(UUID().uuidString.prefix(8)).\(ext)")
      do {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try payload.data.write(to: url, options: [.atomic, .completeFileProtection])
      } catch {
        try? FileManager.default.removeItem(at: dir)
        reply(FlutterError(code: "write", message: nil, details: nil)); return
      }
      folder = dir
      picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    } else if call.method == "import" {
      picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: false)
    } else { reply(FlutterMethodNotImplemented); return }
    pending = reply
    picker.delegate = self
    picker.allowsMultipleSelection = false
    picker.modalPresentationStyle = .fullScreen
    host.present(picker, animated: true)
  }

  private func finish(_ result: Any?) {
    if let dir = folder { try? FileManager.default.removeItem(at: dir) }
    folder = nil
    let reply = pending
    pending = nil
    reply?(result)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(nil) }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let url = urls.first else { finish(nil); return }
    if folder != nil { finish(true); return }
    DispatchQueue.global(qos: .userInitiated).async {
      let granted = url.startAccessingSecurityScopedResource()
      defer { if granted { url.stopAccessingSecurityScopedResource() } }
      var data: Data?
      var error: NSError?
      NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { location in
        guard let file = try? FileHandle(forReadingFrom: location) else { return }
        defer { try? file.close() }
        data = try? file.read(upToCount: 90)
      }
      DispatchQueue.main.async {
        guard let bytes = data, bytes.count == 89 else {
          self.finish(FlutterError(code: "invalid", message: nil, details: nil)); return
        }
        self.finish(FlutterStandardTypedData(bytes: bytes))
      }
    }
  }
}

private final class TakeoutDocuments: NSObject, UIDocumentPickerDelegate {
  private var pending: FlutterResult?
  private var folder = false
  private func failure() -> FlutterError {
    FlutterError(code: "takeout", message: "Không đọc được nguồn trong Tệp.", details: nil)
  }
  func handle(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
    if call.method == "folder" || call.method == "zip" {
      guard pending == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive }),
        var host = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
        reply(failure()); return
      }
      while let visible = host.presentedViewController { host = visible }
      folder = call.method == "folder"
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: folder ? [.folder] : [.zip], asCopy: false)
      picker.delegate = self
      picker.modalPresentationStyle = .fullScreen
      pending = reply
      host.present(picker, animated: true)
      return
    }
    guard let args = call.arguments as? [String:String], let encoded = args["bookmark"],
          let data = Data(base64Encoded: encoded) else { reply(failure()); return }
    DispatchQueue.global(qos: .utility).async {
      var stale = false
      guard let root = try? URL(resolvingBookmarkData: data, options: [.withoutUI],
                                relativeTo: nil, bookmarkDataIsStale: &stale), !stale else {
        DispatchQueue.main.async { reply(self.failure()) }; return
      }
      let access = root.startAccessingSecurityScopedResource()
      defer { if access { root.stopAccessingSecurityScopedResource() } }
      var result: Any?
      let fm = FileManager.default
      var error: NSError?
      NSFileCoordinator().coordinate(readingItemAt: root, options: [.withoutChanges], error: &error) { url in
        do {
          let isDir = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
          let candidates = isDir ? try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) : [url]
          let files = candidates.filter { file in
            guard file.pathExtension.lowercased() == "zip",
              !isDir || file.lastPathComponent.lowercased().hasPrefix("takeout-"),
              let values = try? file.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink == false else { return false }
            return true
          }
          if call.method == "list" {
            result = try files.map { file -> [String:String] in
              let v = try file.resourceValues(forKeys: [.fileSizeKey,.contentModificationDateKey])
              return ["name":file.lastPathComponent, "stamp":"\(v.fileSize ?? 0)-\(v.contentModificationDate?.timeIntervalSince1970 ?? 0)"]
            }
          } else if call.method == "copy", let file = files.first(where: {$0.lastPathComponent == args["name"]}) {
            let dest = fm.temporaryDirectory.appendingPathComponent("kcv-takeout-" + UUID().uuidString + ".zip")
            do {
              try fm.copyItem(at: file, to: dest)
              try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: dest.path)
              result = dest.path
            } catch { try? fm.removeItem(at: dest) }
          }
        } catch { result = nil }
      }
      DispatchQueue.main.async { reply(result ?? self.failure()) }
    }
  }
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let reply = pending
    pending = nil
    reply?(nil)
  }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let reply = pending
    pending = nil
    guard let url = urls.first else { reply?(nil); return }
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    guard let data = try? url.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil) else {
      reply?(failure()); return
    }
    reply?(data.base64EncodedString())
  }
}

// Only encrypted GitHub object PUT bodies enter this file-backed session.
// A 201 is never a backup receipt: Archive.put reads and authenticates the blob.
private final class VaultUploads: NSObject, URLSessionTaskDelegate {
  static let shared = VaultUploads()
  static let identifier = "com.example.kctVault.transfers"
  var finishEvents: (() -> Void)?
  private var replies: [Int:FlutterResult] = [:]
  private lazy var session: URLSession = {
    let config = URLSessionConfiguration.background(withIdentifier: Self.identifier)
    config.isDiscretionary = false
    config.sessionSendsLaunchEvents = true
    config.httpShouldSetCookies = false
    config.urlCredentialStorage = nil
    config.timeoutIntervalForResource = 600
    return URLSession(configuration: config, delegate: self, delegateQueue: .main)
  }()
  func reconnect(_ completion: @escaping () -> Void) {
    finishEvents = completion
    _ = session
  }
  func handle(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
    guard call.method == "put", let args = call.arguments as? [String:Any],
          let path = args["url"] as? String, let url = URL(string:path),
          url.scheme == "https", url.host == "api.github.com",
          url.path.hasPrefix("/repos/"), url.path.contains("/contents/objects/"),
          let token = args["token"] as? String,
          let bytes = args["data"] as? FlutterStandardTypedData else { reply(-1); return }
    session.getAllTasks { tasks in
      DispatchQueue.main.async {
        if let current = tasks.first(where: { $0.originalRequest?.url == url && $0.state == .running }) {
          if self.replies[current.taskIdentifier] == nil { self.replies[current.taskIdentifier] = reply }
          else { reply(-1) }
          return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.allowsCellularAccess = !(args["wifi"] as? Bool ?? true)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("kcv-put-" + UUID().uuidString)

        do {
          try bytes.data.write(to: source, options: [.atomic,.completeFileProtectionUntilFirstUserAuthentication])
          let upload = self.session.uploadTask(with: request, fromFile: source)
          upload.taskDescription = source.lastPathComponent
          self.replies[upload.taskIdentifier] = reply
          upload.resume()
        } catch { try? FileManager.default.removeItem(at: source); reply(-1) }
      }
    }
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if let name = task.taskDescription, name.hasPrefix("kcv-put-"), !name.contains("/") {
      try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent(name))
    }
    let code = (task.response as? HTTPURLResponse)?.statusCode ?? -1
    replies.removeValue(forKey: task.taskIdentifier)?(error == nil ? code : -1)
  }
  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    let callback = finishEvents
    finishEvents = nil
    callback?()
  }
}

// One export at a time. Media never leaves this process until the Files picker.
private final class MemoryMovie {
  private let queue = DispatchQueue(label: "kcv.movie", qos: .userInitiated)
  private let lock = NSLock()
  private var aborted = false
  private var busy = false
  func cancel() { lock.lock(); aborted = true; lock.unlock() }
  private func check() throws {
    lock.lock(); defer {lock.unlock()}
    if aborted { throw CocoaError(.userCancelled) }
  }
  func render(_ call: FlutterMethodCall, reply: @escaping FlutterResult, picker: KeyDocuments, channel:FlutterMethodChannel?, smoke:Bool = false) {
    guard !busy, let args = call.arguments as? [String:Any],
      let images = args["images"] as? [FlutterStandardTypedData], (1...30).contains(images.count),
      let seconds = args["seconds"] as? Int, (2...5).contains(seconds) else { reply(false); return }
    let formats = ["9:16":(720,1280),"16:9":(1280,720),"1:1":(720,720),"4:5":(720,900)]
    let (width,height) = formats[args["format"] as? String ?? ""] ?? (720,1280)
    let title = String((args["title"] as? String ?? "").prefix(80))
    let dates = args["dates"] as? [String] ?? []
    busy = true
    lock.lock(); aborted = false; lock.unlock()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kcv-movie-" + UUID().uuidString)
    let url = folder.appendingPathComponent("KCT-Vault.mp4")
    queue.async {
      defer {DispatchQueue.main.async { self.busy = false }}
      do {
        let fm = FileManager.default
        let disk = try fm.attributesOfFileSystem(forPath: fm.temporaryDirectory.path)
        guard let remaining = disk[.systemFreeSize] as? NSNumber, remaining.int64Value > Int64(images.count * seconds * 650000 + 16000000) else { throw CocoaError(.fileWriteOutOfSpace) }
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.protectionKey:FileProtectionType.complete])
        let writer = try AVAssetWriter(outputURL:url,fileType:.mp4)
        let input = AVAssetWriterInput(mediaType:.video,outputSettings:[
          AVVideoCodecKey:AVVideoCodecType.h264, AVVideoWidthKey:width, AVVideoHeightKey:height,
          AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:3000000]])
        let adapter = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
          kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
          kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height])
        guard writer.canAdd(input) else {throw CocoaError(.fileWriteUnknown)}
        writer.add(input)
        guard writer.startWriting() else {throw CocoaError(.fileWriteUnknown)}
        writer.startSession(atSourceTime:.zero)
        defer {if writer.status == .writing {writer.cancelWriting()}}
        let fps = 24
        var previous: UIImage?
        for (index,raw) in images.enumerated() {
          guard let image = UIImage(data:raw.data), let pool = adapter.pixelBufferPool else {throw CocoaError(.fileReadCorruptFile)}
          for tick in 0..<(seconds*fps) {
            try self.check()
            let deadline = Date().addingTimeInterval(15)
            while !input.isReadyForMoreMediaData {
              try self.check()
              guard writer.status == .writing && Date()<deadline else {throw CocoaError(.fileWriteUnknown)}
              Thread.sleep(forTimeInterval:0.008)
            }
            try autoreleasepool {
              var buffer: CVPixelBuffer?
              guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&buffer)==kCVReturnSuccess,let frame = buffer else {throw CocoaError(.fileWriteUnknown)}
              CVPixelBufferLockBaseAddress(frame,[])
              do {
                defer {CVPixelBufferUnlockBaseAddress(frame,[])}
                guard let ctx = CGContext(data:CVPixelBufferGetBaseAddress(frame),width:width,height:height,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(frame),space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) else {throw CocoaError(.fileWriteUnknown)}
                let w = CGFloat(width), h = CGFloat(height)
                ctx.setFillColor(UIColor.black.cgColor);ctx.fill(CGRect(x:0,y:0,width:w,height:h))
                ctx.translateBy(x:0,y:h);ctx.scaleBy(x:1,y:-1)
                UIGraphicsPushContext(ctx);defer {UIGraphicsPopContext()}
                func draw(_ photo:UIImage,_ alpha:CGFloat) {
                  let scale = min(w/photo.size.width,h/photo.size.height)
                  let x = photo.size.width*scale, y = photo.size.height*scale
                  photo.draw(in:CGRect(x:(w-x)/2,y:(h-y)/2,width:x,height:y),blendMode:.normal,alpha:alpha)
                }
                let alpha = previous == nil ? 1 : min(1,CGFloat(tick)/10)
                if alpha<1,let old = previous {draw(old,1-alpha)}
                draw(image,alpha)
                let caption = (index == 0 ? title + "\n" : "") + (index < dates.count ? dates[index] : "")
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                let shadow = NSShadow()
                shadow.shadowColor = UIColor.black;shadow.shadowBlurRadius = 5
                (caption as NSString).draw(in:CGRect(x:24,y:h-116,width:w-48,height:108),withAttributes:[.foregroundColor:UIColor.white,.font:UIFont.systemFont(ofSize:24,weight:.semibold),.paragraphStyle:style,.shadow:shadow])
              }
              let time = CMTime(value:Int64(index*seconds*fps+tick),timescale:Int32(fps))
              guard adapter.append(frame,withPresentationTime:time) else {throw CocoaError(.fileWriteUnknown)}
            }
          }
          let doneFrames = Double(index+1)/Double(images.count)
          DispatchQueue.main.async {channel?.invokeMethod("renderProgress",arguments:doneFrames)}
          previous = image
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value:0)
        writer.finishWriting {done.signal()}
        guard done.wait(timeout:.now()+60) == .success,writer.status == .completed else {throw CocoaError(.fileWriteUnknown)}
        try self.check()
        if smoke {
          let asset = AVURLAsset(url:url)
          let decoder = AVAssetImageGenerator(asset:asset)
          let sample = try decoder.copyCGImage(at:CMTime(seconds:1,preferredTimescale:24),actualTime:nil)
          let stamp = "MP4 decoded " + String(sample.width) + "x" + String(sample.height) + " " + String(CMTimeGetSeconds(asset.duration)) + "s"
          let log = fm.urls(for:.cachesDirectory,in:.userDomainMask).first!.appendingPathComponent("kcv-render-check.txt")
          try stamp.write(to:log,atomically:true,encoding:.utf8)
          try? fm.removeItem(at:folder)
          DispatchQueue.main.async {reply(true)}
          return
        }
        DispatchQueue.main.async {
          guard UIApplication.shared.applicationState == .active, (try? self.check()) != nil else {try? fm.removeItem(at:folder);reply(false);return}
          picker.exportMovie(url,reply:reply)
        }
      } catch {
        try? FileManager.default.removeItem(at:folder)
        DispatchQueue.main.async {reply(FlutterError(code:"movie",message:nil,details:nil))}
      }
    }
  }
}
