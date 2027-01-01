import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = registrar(forPlugin: "DeckhandPhone") {
      answerCalls(on: registrar.messenger())
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// The other end is lib/core/device.
  private func answerCalls(on messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "dev.deckhand/phone", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "uptime":
        // Goes on while the phone sleeps, and doesn't change with the date.
        result(Int(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000))
      case "copySensitive":
        let arguments = call.arguments as? [String: Any]
        let text = arguments?["text"] as? String ?? ""
        let seconds = arguments?["seconds"] as? Int ?? 60
        // The phone removes it by itself, and doesn't offer it to the person's other devices.
        UIPasteboard.general.setItems(
          [["public.utf8-plain-text": text]],
          options: [.localOnly: true, .expirationDate: Date(timeIntervalSinceNow: TimeInterval(seconds))]
        )
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
