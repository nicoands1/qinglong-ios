import Flutter
import UIKit
import Network

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var browser: Any?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "qlclient/net", binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "requestLocalNetwork":
          self?.requestLocalNetwork(result: result)
        case "probeTcp":
          let args = call.arguments as? [String: Any]
          let host = (args?["host"] as? String) ?? ""
          let port = (args?["port"] as? Int) ?? 5700
          if host.isEmpty {
            result(false)
          } else {
            self?.probeTcp(host: host, port: UInt16(truncatingIfNeeded: port), result: result)
          }
        case "openAppSettings":
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url, options: [:]) { ok in result(ok) }
          } else {
            result(false)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func startBrowser() {
    stopBrowser()
    if #available(iOS 13.0, *) {
      let params = NWParameters()
      params.includePeerToPeer = true
      let b = NWBrowser(for: .bonjour(type: "_services._dns-sd._udp", domain: nil), using: params)
      browser = b
      b.start(queue: .main)
    }
  }

  private func stopBrowser() {
    if #available(iOS 13.0, *), let b = browser as? NWBrowser {
      b.cancel()
    }
    browser = nil
  }

  /// 只起 Bonjour 浏览：首次调用系统必弹「本地网络」授权框。
  private func requestLocalNetwork(result: @escaping FlutterResult) {
    if #available(iOS 13.0, *) {
      stopBrowser()
      let params = NWParameters()
      params.includePeerToPeer = true
      let b = NWBrowser(for: .bonjour(type: "_services._dns-sd._udp", domain: nil), using: params)
      browser = b
      var done = false
      let finish: (Bool) -> Void = { ok in
        if done { return }
        done = true
        b.cancel()
        result(ok)
      }
      b.stateUpdateHandler = { state in
        switch state {
        case .ready:
          finish(true)
        case .waiting:
          finish(false)
        case .failed:
          finish(false)
        default:
          break
        }
      }
      b.browseResultsChangedHandler = { results, _ in
        if !results.isEmpty {
          finish(true)
        }
      }
      b.start(queue: .main)
      DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) {
        finish(false)
      }
    } else {
      result(true)
    }
  }

  /// 浏览 + 直连目标端口：ready = 权限已放行且端口可达；被拒 → waiting(policyDenied)。
  private func probeTcp(host: String, port: UInt16, result: @escaping FlutterResult) {
    startBrowser()

    let conn = NWConnection(
      host: NWEndpoint.Host(host),
      port: NWEndpoint.Port(rawValue: port) ?? NWEndpoint.Port(rawValue: 5700)!,
      using: .tcp)
    var done = false
    let finish: (Bool) -> Void = { [weak self] ok in
      if done { return }
      done = true
      conn.cancel()
      self?.stopBrowser()
      result(ok)
    }
    conn.stateUpdateHandler = { state in
      switch state {
      case .ready:
        finish(true)
      case .waiting:
        finish(false)
      case .failed:
        finish(false)
      default:
        break
      }
    }
    conn.start(queue: .main)
    DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) {
      finish(false)
    }
  }
}
