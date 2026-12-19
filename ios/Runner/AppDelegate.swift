import Flutter
import UIKit
import Security
import QuickLook
import AVFoundation
import Speech
import SafariServices
import WebKit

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

final class SPSHTMLPreviewController: UIViewController {
  private let htmlContent: String
  private let baseURL: URL?
  private let pageTitle: String

  init(html: String, baseURL: URL?, title: String) {
    self.htmlContent = html
    self.baseURL = baseURL
    self.pageTitle = title
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    title = pageTitle
    navigationItem.rightBarButtonItem = UIBarButtonItem(
      title: "完成",
      style: .done,
      target: self,
      action: #selector(closePreview)
    )
    let config = WKWebViewConfiguration()
    config.allowsInlineMediaPlayback = true
    let webView = WKWebView(frame: .zero, configuration: config)
    webView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(webView)
    NSLayoutConstraint.activate([
      webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
    webView.loadHTMLString(htmlContent, baseURL: baseURL)
  }

  @objc private func closePreview() {
    dismiss(animated: true)
  }
}

final class SPSNativeBridge: NSObject, FlutterPlugin, QLPreviewControllerDataSource {
  private let speechEngine = AVAudioEngine()
  private var speechRequest: SFSpeechAudioBufferRecognitionRequest?
  private var speechTask: SFSpeechRecognitionTask?
  private var speechGeneration = UUID()
  private var speechText = ""
  private var speechLevel: Float = 0
  private var speechActive = false
  private var speechError = ""
  private var speechTapInstalled = false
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

  private func resolvedSandboxPath(_ path: String) -> URL? {
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
    guard url.path.hasPrefix(home + "/"), FileManager.default.fileExists(atPath: url.path) else {
      return nil
    }
    return url
  }

  private func topViewController() -> UIViewController? {
    var presenter = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }?.rootViewController
    while let top = presenter?.presentedViewController { presenter = top }
    return presenter
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "appVersion":
      result(["version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", "build": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""])
    case "speechStart":
      stopSpeech()
      let startGeneration = speechGeneration
      guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")), recognizer.isAvailable else { result(FlutterError(code: "speech", message: "系统语音当前不可用，可以使用键盘输入。", details: nil)); return }
      SFSpeechRecognizer.requestAuthorization { status in
        guard startGeneration == self.speechGeneration else { DispatchQueue.main.async { result(FlutterError(code: "cancelled", message: "语音输入已取消。", details: nil)) }; return }
        guard status == .authorized else { DispatchQueue.main.async { result(FlutterError(code: "speech_permission", message: "请在系统设置中允许语音识别，也可直接输入文字。", details: nil)) }; return }
        AVAudioSession.sharedInstance().requestRecordPermission { allowed in
          DispatchQueue.main.async {
            guard startGeneration == self.speechGeneration else { result(FlutterError(code: "cancelled", message: "语音输入已取消。", details: nil)); return }
            guard allowed else { result(FlutterError(code: "microphone", message: "请在系统设置中允许麦克风。", details: nil)); return }
            do {
              self.audioPlayer?.stop()
              try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
              try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
              self.speechText = ""; self.speechLevel = 0; self.speechError = ""
              let request = SFSpeechAudioBufferRecognitionRequest()
              request.shouldReportPartialResults = true
              if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
              self.speechRequest = request
              let input = self.speechEngine.inputNode
              let format = input.outputFormat(forBus: 0)
              guard format.sampleRate > 0, format.channelCount > 0 else { throw NSError(domain: "speech", code: 1) }
              input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
                if let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 {
                  var sum: Float = 0
                  for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
                  let rms = sqrt(sum / Float(buffer.frameLength))
                  DispatchQueue.main.async { self.speechLevel = min(1, max(0, (20 * log10(max(rms, 0.00001)) + 55) / 55)) }
                }
              }
              self.speechTapInstalled = true
              self.speechActive = true
              let generation = self.speechGeneration
              self.speechTask = recognizer.recognitionTask(with: request) { response, error in
                DispatchQueue.main.async {
                  guard generation == self.speechGeneration else { return }
                  if let response = response { self.speechText = response.bestTranscription.formattedString }
                  if error != nil || response?.isFinal == true {
                    if error != nil && self.speechActive { self.speechError = "语音已结束或中断，已识别文字保留，可继续输入。" }
                    self.stopSpeech()
                  }
                }
              }
              self.speechEngine.prepare()
              try self.speechEngine.start()
              result(true)
            } catch { self.stopSpeech(); result(FlutterError(code: "speech", message: "无法启动系统语音，请重试或直接输入。", details: nil)) }
          }
        }
      }
    case "speechState": result(["text": speechText, "level": speechLevel, "active": speechActive, "error": speechError])
    case "speechStop":
      stopSpeech()
      result(["text": speechText, "level": speechLevel, "active": false, "error": speechError])
    case "openWeChat":
      guard let url = URL(string: "weixin://") else { result(false); return }
      DispatchQueue.main.async { UIApplication.shared.open(url, options: [:]) { result($0) } }
    case "openURL":
      guard let raw = call.arguments as? String, let url = URL(string: raw), let scheme = url.scheme, ["https", "http", "tel"].contains(scheme), url.user == nil, url.password == nil else { result(false); return }
      if scheme == "tel", raw.range(of: "^tel:\\+?[0-9]{5,20}$", options: .regularExpression) == nil { result(false); return }
      DispatchQueue.main.async { UIApplication.shared.open(url, options: [:]) { result($0) } }
    case "openInAppURL":
      guard let raw = call.arguments as? String, let url = URL(string: raw), let scheme = url.scheme, ["https", "http"].contains(scheme), url.user == nil, url.password == nil else { result(false); return }
      DispatchQueue.main.async {
        guard let presenter = self.topViewController() else { result(false); return }
        let safari = SFSafariViewController(url: url)
        safari.modalPresentationStyle = .pageSheet
        presenter.present(safari, animated: true) { result(true) }
      }
    case "previewHTML":
      guard let args = call.arguments as? [String: Any], let html = args["html"] as? String else { result(false); return }
      let pageTitle = (args["title"] as? String) ?? "H5 预览"
      let base = (args["baseUrl"] as? String).flatMap { URL(string: $0) }
      DispatchQueue.main.async {
        guard let presenter = self.topViewController() else { result(false); return }
        let viewer = SPSHTMLPreviewController(html: html, baseURL: base, title: pageTitle)
        let nav = UINavigationController(rootViewController: viewer)
        nav.modalPresentationStyle = .fullScreen
        presenter.present(nav, animated: true) { result(true) }
      }
    case "audioLoad":
      guard let path = call.arguments as? String, let url = resolvedSandboxPath(path) else {
        result(FlutterError(code: "file", message: "原音文件不可用", details: nil)); return
      }
      do {
        audioPlayer?.stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
        audioPlayer = try AVAudioPlayer(contentsOf: url)
        audioPlayer?.prepareToPlay()
        result(["duration": audioPlayer?.duration ?? 0])
      } catch {
        result(FlutterError(code: "audio", message: "无法读取此音频格式", details: nil))
      }
    case "audioPlay":
      if let player = audioPlayer {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        result(player.play())
      } else {
        result(false)
      }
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
      guard let path = call.arguments as? String, let url = resolvedSandboxPath(path) else {
        result(FlutterError(code: "file", message: "预览文件不存在", details: nil)); return
      }
      previewURL = url
      DispatchQueue.main.async {
        guard let presenter = self.topViewController() else { result(false); return }
        let controller = QLPreviewController()
        controller.dataSource = self
        presenter.present(controller, animated: true) { result(true) }
      }
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func stopSpeech() {
    let wasActive = speechActive || speechTapInstalled
    speechActive = false
    speechGeneration = UUID()
    speechEngine.stop()
    if speechTapInstalled { speechEngine.inputNode.removeTap(onBus: 0); speechTapInstalled = false }
    speechRequest?.endAudio(); speechTask?.cancel()
    speechTask = nil; speechRequest = nil; speechLevel = 0
    if wasActive { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
  }

  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { previewURL == nil ? 0 : 1 }
  func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
    previewURL! as NSURL
  }
}
