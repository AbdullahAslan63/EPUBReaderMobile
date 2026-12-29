import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OpenedFilesPlugin") {
      OpenedFilesPlugin.register(with: registrar)
    }
  }
}

/// Başka uygulamadan açılan EPUB'ları Dart'a (OpenedFilesService) verir.
class OpenedFilesPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private let channel: FlutterMethodChannel
  private var opened: [[String: String]] = []

  init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.siraze.app/opened_files", binaryMessenger: registrar.messenger())
    let plugin = OpenedFilesPlugin(channel: channel)
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.addSceneDelegate(plugin)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "take" else {
      result(FlutterMethodNotImplemented)
      return
    }
    result(opened)
    opened.removeAll()
  }

  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    return receive(connectionOptions?.urlContexts ?? [])
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    return receive(URLContexts)
  }

  /// Sistem dosyayı Documents/Inbox içine kopyalar; Dart alınca siler.
  private func receive(_ contexts: Set<UIOpenURLContext>) -> Bool {
    let files = contexts.map { $0.url }.filter { $0.isFileURL }
    guard !files.isEmpty else { return false }
    opened += files.map { ["name": $0.lastPathComponent, "path": $0.path] }
    channel.invokeMethod("opened", arguments: nil)
    return true
  }
}
