import AuthenticationServices
import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private func handleBaidu(_ activity: NSUserActivity) -> Bool {
    guard activity.activityType == NSUserActivityTypeBrowsingWeb,
      let url = activity.webpageURL, BaiduLogin.shared.isCallback(url)
    else { return false }
    // Even a rejected or cold-start callback must not reach Flutter or other plugins.
    activity.webpageURL = nil
    BaiduLogin.shared.receive(url)
    return true
  }

  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    for activity in connectionOptions.userActivities {
      _ = handleBaidu(activity)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    if handleBaidu(userActivity) { return }
    super.scene(scene, continue: userActivity)
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    BaiduLogin.shared.resume()
  }
}

/// Only the single foreground scene may initiate login. No credential survives a cold callback.
final class BaiduLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
  static let shared = BaiduLogin()
  private var session: ASWebAuthenticationSession?
  private weak var window: UIWindow?

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    return window ?? ASPresentationAnchor()
  }

  private func clearSession() {
    pending = nil
    session?.cancel()
    session = nil
    window = nil
  }
  private struct Request {
    let state: String
    let redirect: String
    let result: FlutterResult
    var callback: String?
  }
  private var pending: Request?
  private let host = Bundle.main.object(forInfoDictionaryKey: "BaiduRedirectHost") as? String

  func isCallback(_ url: URL) -> Bool {
    guard let host = host, !host.isEmpty else { return false }
    return url.host?.lowercased() == host && url.path == "/oauth/baidu"
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "cancel" {
      if let current = pending, let state = call.arguments as? String, current.state == state {
        clearSession()
        current.result(nil)
      }
      result(nil)
      return
    }
    guard call.method == "authorize" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard #available(iOS 17.4, *) else {
      result(FlutterError(code: "requires_ios_17_4", message: nil, details: nil))
      return
    }
    let foreground = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive }
    guard pending == nil, let anchor = (foreground as? UIWindowScene)?.keyWindow,
      Bundle.main.object(forInfoDictionaryKey: "BaiduEntitlementsSuffix") as? String == "Baidu",
      let host = host, !host.isEmpty, let raw = call.arguments as? String,
      let parts = URLComponents(string: raw), let url = parts.url,
      parts.scheme == "https", parts.host == "openapi.baidu.com", parts.port == nil,
      parts.user == nil, parts.password == nil, parts.fragment == nil,
      parts.percentEncodedPath == "/oauth/2.0/authorize", let query = parts.queryItems,
      Set(query.map { $0.name }).count == query.count,
      query.first(where: { $0.name == "response_type" })?.value == "token",
      let redirect = query.first(where: { $0.name == "redirect_uri" })?.value,
      redirect == "https://\(host)/oauth/baidu",
      let state = query.first(where: { $0.name == "state" })?.value, !state.isEmpty
    else {
      result(FlutterError(code: "link_unavailable", message: nil, details: nil))
      return
    }
    // Keep the login in a system authentication session, not a general-purpose URL handoff.
    let login = ASWebAuthenticationSession(
      url: url, callback: .https(host: host, path: "/oauth/baidu")
    ) { [weak self] callback, error in
      DispatchQueue.main.async {
        guard let self = self, self.pending?.state == state else { return }
        if let callback = callback {
          self.receive(callback)
          if self.pending == nil || self.pending?.callback != nil { return }
        }
        self.clearSession()
        if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
          result(nil)
        } else {
          result(FlutterError(code: "invalid_callback", message: nil, details: nil))
        }
      }
    }
    window = anchor
    login.presentationContextProvider = self
    pending = Request(state: state, redirect: redirect, result: result)
    session = login
    if !login.start() {
      clearSession()
      result(FlutterError(code: "browser_unavailable", message: nil, details: nil))
    }
  }

  func receive(_ url: URL) {
    let link = url.absoluteString
    guard let request = pending, request.callback == nil, link.utf8.count <= 8192,
      link.hasPrefix(request.redirect + "#") else { return }
    // Treat the encoded fragment as a query so escaped field names count as duplicates.
    let fragment = link.dropFirst(request.redirect.count + 1)
    guard !fragment.contains("#"),
      let states = URLComponents(string: "?\(fragment)")?.queryItems?.filter({ $0.name == "state" }),
      states.count == 1, states[0].value == request.state else { return }
    pending?.callback = link
    resume()
  }

  func resume() {
    guard UIApplication.shared.applicationState == .active,
      let request = pending, let link = request.callback else { return }
    clearSession()
    request.result(link)
  }
}
