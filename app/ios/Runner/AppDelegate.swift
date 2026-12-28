import Flutter
import UIKit

#if canImport(QilvCore)
import QilvCore
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let coreChannelName = "qilv/ios"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "QilvCoreBridge") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: coreChannelName,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "startCore":
        self?.startCore(call: call, result: result)
      case "stopCore":
        self?.stopCore(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func startCore(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard
      let args = call.arguments as? [String: Any],
      let dataDir = args["dataDir"] as? String,
      let token = args["token"] as? String,
      !dataDir.isEmpty,
      !token.isEmpty
    else {
      result(FlutterError(code: "bad_args", message: "dataDir and token are required", details: nil))
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        try FileManager.default.createDirectory(
          atPath: dataDir,
          withIntermediateDirectories: true,
          attributes: nil
        )
        #if canImport(QilvCore)
        // gomobile exports Go's (int, error) result as an out-parameter plus a
        // boolean success flag and an NSError pointer.
        var port: Int = 0
        var startError: NSError?
        if !QilvcoreStart(dataDir, token, &port, &startError) {
          throw startError ?? NSError(
            domain: "io.github.intersetwq.qilv",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "The local Go core failed to start"]
          )
        }
        DispatchQueue.main.async {
          result(Int(port))
        }
        #else
        throw NSError(
          domain: "io.github.intersetwq.qilv",
          code: -1,
          userInfo: [
            NSLocalizedDescriptionKey:
              "QilvCore XCFramework is missing; run scripts/build-ios.sh on macOS"
          ]
        )
        #endif
      } catch {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "core_error",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      }
    }
  }

  private func stopCore(result: FlutterResult) {
    #if canImport(QilvCore)
    var stopError: NSError?
    _ = QilvcoreStop(&stopError)
    #endif
    result(true)
  }
}
