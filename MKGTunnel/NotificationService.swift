import Foundation
import UIKit
import UserNotifications

/// Local notifications for VPN connect/disconnect/failure. The delegate is set
/// before the app finishes launching so banners also show while the app is open.
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()
    private var didRequestAuthorization = false
    private let lock = NSLock()

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorizationIfNeeded() {
        lock.lock()
        let shouldRequest = !didRequestAuthorization
        didRequestAuthorization = true
        lock.unlock()
        guard shouldRequest else { return }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            // Authorization state is checked again when a notification is posted.
        }
    }

    func notifyConnected(serverName: String, networkName: String?, isKhmer: Bool) {
        let title = isKhmer ? "MKG TUNNEL · បានភ្ជាប់" : "MKG TUNNEL · Connected"
        var body = isKhmer ? "VPN បានភ្ជាប់រួចរាល់ — \(serverName)" : "VPN connected — \(serverName)"
        if let networkName, !networkName.isEmpty {
            body += isKhmer ? " · \(networkName)" : " · \(networkName)"
        }
        deliver(title: title, body: body)
    }

    func notifyDisconnected(isKhmer: Bool) {
        deliver(
            title: "MKG TUNNEL",
            body: isKhmer ? "VPN បានផ្តាច់រួចរាល់" : "VPN disconnected"
        )
    }

    func notifyFailed(serverName: String, reason: String, isKhmer: Bool) {
        let title = isKhmer ? "MKG TUNNEL · ភ្ជាប់មិនបាន" : "MKG TUNNEL · Connection failed"
        let body = isKhmer
            ? "មិនអាចភ្ជាប់ \(serverName) បានទេ — \(reason)"
            : "Could not connect \(serverName) — \(reason)"
        deliver(title: title, body: body)
    }

    private func deliver(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { [weak self] settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                self?.post(title: title, body: body)
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    if granted { self?.post(title: title, body: body) }
                }
            default:
                break
            }
        }
    }

    private func post(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .active
        let request = UNNotificationRequest(
            identifier: "mkg.vpn.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = NotificationService.shared
        NotificationService.shared.requestAuthorizationIfNeeded()
        return true
    }
}
