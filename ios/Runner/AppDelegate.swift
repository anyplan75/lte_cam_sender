import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // 첫 프레임 이후 로컬 네트워크 권한 유도 (백그라운드에서는 다이얼로그가 안 뜸)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
      LocalNetworkProbe.trigger()
    }
    return ok
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StreamPlugin")
    if let registrar {
      StreamPlugin.register(with: registrar)
    }
  }
}
