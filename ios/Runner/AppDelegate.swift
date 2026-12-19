import Flutter
import UIKit
import Security
import QuickLook
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var nativeBridge: SPSNativeBridge?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SPSNativeBridge") {
      let bridge = SPSNativeBridge()
      nativeBridge = bridge
      let channel = FlutterMethodChannel(name: "sps/native", binaryMessenger: registrar.messenger())
      registrar.addMethodCallDelegate(bridge, channel: channel)
    }
  }
}

final class SPSNativeBridge: NSObject, FlutterPlugin, QLPreviewControllerDataSource {
  private var previewURL: URL?
  private var audioPlayer: AVAudioPlayer?
  private let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "sps.advisor.session",
    kSecAttrAccount as String: "primary"
  ]
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "sps/native", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(SPSNativeBridge(), channel: channel)
  }
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "openURL":
      guard let raw = call.arguments as? String, let url = URL(string: raw), let scheme = url.scheme, ["https", "http", "tel"].contains(scheme), url.user == nil, url.password == nil else { result(false); return }
      if scheme == "tel", raw.range(of: "^tel:\\+?[0-9]{5,20}$", options: .regularExpression) == nil { result(false); return }
      DispatchQueue.main.async { UIApplication.shared.open(url, options: [:]) { result($0) } }
    case "audioLoad":
      guard let path = call.arguments as? String else { result(false); return }
      let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
      guard url.path.hasPrefix(NSHomeDirectory() + "/"), FileManager.default.fileExists(atPath: url.path) else { result(FlutterError(code: "file", message: "原音文件不可用", details: nil)); return }
      do {
        audioPlayer?.stop()
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try AVAudioSession.sharedInstance().setActive(true)
        audioPlayer = try AVAudioPlayer(contentsOf: url)
        audioPlayer?.prepareToPlay()
        result(["duration": audioPlayer?.duration ?? 0])
      } catch { result(FlutterError(code: "audio", message: "无法读取此音频格式", details: nil)) }
    case "audioPlay": result(audioPlayer?.play() ?? false)
    case "audioPause": audioPlayer?.pause(); result(true)
    case "audioStop":
      if audioPlayer != nil {
        audioPlayer?.stop(); audioPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
      result(true)
    case "audioSeek":
      if let value = call.arguments as? NSNumber, let player = audioPlayer { player.currentTime = min(max(0, value.doubleValue), player.duration) }
      result(true)
    case "audioState": result(["position": audioPlayer?.currentTime ?? 0, "duration": audioPlayer?.duration ?? 0, "playing": audioPlayer?.isPlaying ?? false])
    case "storeSession":
      guard let value = call.arguments as? String, let data = value.data(using: .utf8) else {
        result(FlutterError(code: "invalid", message: "会话数据无效", details: nil)); return
      }
      let update: [String: Any] = [kSecValueData as String: data]
      var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
      if status == errSecItemNotFound {
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        status = SecItemAdd(add as CFDictionary, nil)
      }
      result(status == errSecSuccess ? true : FlutterError(code: "keychain", message: "无法保存登录会话", details: nil))
    case "readSession":
      var read = query
      read[kSecReturnData as String] = true
      read[kSecMatchLimit as String] = kSecMatchLimitOne
      var item: CFTypeRef?
      let status = SecItemCopyMatching(read as CFDictionary, &item)
      if status == errSecItemNotFound { result(nil) }
      else if status == errSecSuccess, let data = item as? Data { result(String(data: data, encoding: .utf8)) }
      else { result(FlutterError(code: "keychain", message: "暂时无法读取登录会话", details: nil)) }
    case "clearSession":
      let status = SecItemDelete(query as CFDictionary)
      result(status == errSecSuccess || status == errSecItemNotFound)
    case "previewFile":
      guard let path = call.arguments as? String else { result(false); return }
      let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
      guard url.path.hasPrefix(NSHomeDirectory() + "/"), FileManager.default.fileExists(atPath: url.path) else {
        result(FlutterError(code: "file", message: "预览文件不存在", details: nil)); return
      }
      previewURL = url
      DispatchQueue.main.async {
        var presenter = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
          .flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
        while let top = presenter?.presentedViewController { presenter = top }
        guard let presenter = presenter else { result(false); return }
        let controller = QLPreviewController()
        controller.dataSource = self
        presenter.present(controller, animated: true) { result(true) }
      }
    default: result(FlutterMethodNotImplemented)
    }
  }
  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { previewURL == nil ? 0 : 1 }
  func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
    previewURL! as NSURL
  }
}
