import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var sharingBackup = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FlutterMethodChannel(
      name: "shunshou/baidu", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      BaiduLogin.shared.handle(call, result: result)
    }
    let channel = FlutterMethodChannel(
      name: "shunshou/backup", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "shareBackup" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let scene = UIApplication.shared.connectedScenes.first {
        $0.activationState == .foregroundActive
      } as? UIWindowScene
      guard let self = self,
        let presenter = scene?.keyWindow?.rootViewController as? FlutterViewController,
        let view = presenter.viewIfLoaded, view.window?.isKeyWindow == true, !view.bounds.isEmpty
      else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      self.shareBackup(call.arguments, from: presenter, result: result)
    }
  }

  private func shareBackup(
    _ arguments: Any?, from presenter: UIViewController, result: @escaping FlutterResult
  ) {
    guard !sharingBackup, presenter.presentedViewController == nil,
      !presenter.isBeingDismissed, presenter.transitionCoordinator == nil
    else {
      result(FlutterError(code: "busy", message: nil, details: nil))
      return
    }
    guard let path = (arguments as? [String: Any])?["path"] as? String,
      let file = snapshotURL(for: path)
    else {
      result(FlutterError(code: "invalid_backup", message: nil, details: nil))
      return
    }

    let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    if let popover = sheet.popoverPresentationController {
      let bounds = presenter.view.bounds
      popover.sourceView = presenter.view
      popover.sourceRect = CGRect(x: bounds.midX, y: bounds.midY, width: 1, height: 1)
      popover.permittedArrowDirections = []
    }
    sharingBackup = true
    sheet.completionWithItemsHandler = { [weak self] _, completed, _, error in
      self?.sharingBackup = false
      if let error = error as? CocoaError, error.code == .userCancelled {
        result(false)
      } else if error != nil {
        result(FlutterError(code: "share_failed", message: nil, details: nil))
      } else {
        // Only the system activity reports completion. The client controls the upload.
        result(completed)
      }
    }
    presenter.present(sheet, animated: true)
    if sheet.presentingViewController == nil {
      sheet.completionWithItemsHandler = nil
      sharingBackup = false
      result(FlutterError(code: "unavailable", message: nil, details: nil))
    }
  }

  private func snapshotURL(for path: String) -> URL? {
    guard let support = NSSearchPathForDirectoriesInDomains(
      .applicationSupportDirectory, .userDomainMask, true
    ).first, path.hasPrefix(support + "/") else { return nil }

    // Match BackupFiles.snapshot's manual directory, unique slot and safe JSON filename.
    let relative = String(path.dropFirst(support.count + 1))
    let pattern = #"\Abackups-(?:[0-9a-f]{2})+/[0-9]+-[a-zA-Z0-9_-]+/"#
      + #"(?!(?i:con|prn|aux|nul|com\p{N}|lpt\p{N})\.)"#
      + #"[\p{L}\p{N}_-]+(?: [\p{L}\p{N}_-]+)*\.(?i:json)\z"#
    guard relative.range(of: pattern, options: .regularExpression) != nil else { return nil }

    let root = URL(fileURLWithPath: support, isDirectory: true).resolvingSymlinksInPath()
    let file = URL(fileURLWithPath: path, isDirectory: false)
    guard file.resolvingSymlinksInPath().path == root.path + "/" + relative,
      let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
      info.isRegularFile == true, (info.fileSize ?? 0) > 0,
      FileManager.default.isReadableFile(atPath: file.path)
    else { return nil }
    return file
  }
}
