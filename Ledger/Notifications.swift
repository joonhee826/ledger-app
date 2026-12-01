import SwiftUI
import UIKit
import UserNotifications

/// 알림을 눌렀을 때 어느 탭으로 갈지 (0 내역, 1 통계, 2 가져오기, 3 설정)
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab = 0
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UserDefaults.standard.register(defaults: [
            "eveningOn": true,
            "eveningMinutes": 22 * 60,      // 저녁 10시
            "morningOn": true,
            "morningMinutes": 9 * 60,       // 아침 9시
            "subNotifyOn": true
        ])
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // 앱이 켜져 있을 때도 알림 배너를 보여줌
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    // 알림을 누르면 해당 탭으로 이동
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let isSub = response.notification.request.identifier.hasPrefix("sub-")
        await MainActor.run { Router.shared.tab = isSub ? 3 : 2 }
    }
}

struct SubSnapshot {
    let uuid: String
    let name: String
    let amount: Int
    let dues: [Date]
}

enum NotificationManager {
    static let eveningID = "daily-evening"
    static let morningID = "daily-morning"

    static func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// 설정대로 매일 반복 알림(저녁/아침)을 다시 등록
    static func rescheduleDaily() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [eveningID, morningID])

        let d = UserDefaults.standard
        if d.bool(forKey: "eveningOn") {
            await addDaily(id: eveningID, minutes: d.integer(forKey: "eveningMinutes"),
                           body: "오늘의 지출을 제출하세요~")
        }
        if d.bool(forKey: "morningOn") {
            await addDaily(id: morningID, minutes: d.integer(forKey: "morningMinutes"),
                           body: "어제의 지출을 제출해주세요!")
        }
    }

    private static func addDaily(id: String, minutes: Int, body: String) async {
        let content = UNMutableNotificationContent()
        content.title = "가계부"
        content.body = body
        content.sound = .default

        var comps = DateComponents()
        comps.hour = minutes / 60
        comps.minute = minutes % 60
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// 정기구독: 결제일 하루 전 아침 9시에 알림 (앞으로 몇 번 치만 미리 등록, 앱을 열 때마다 갱신)
    static func rescheduleSubscriptions(_ snaps: [SubSnapshot], enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("sub-") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard enabled else { return }

        let cal = Calendar.current
        var count = 0
        for s in snaps {
            for due in s.dues {
                guard count < 40 else { return }          // iOS는 예약 알림을 64개까지만 허용
                guard let day = cal.date(byAdding: .day, value: -1, to: due) else { continue }
                var c = cal.dateComponents([.year, .month, .day], from: day)
                c.hour = 9
                c.minute = 0
                guard let fire = cal.date(from: c), fire > Date() else { continue }

                let content = UNMutableNotificationContent()
                content.title = "정기구독 결제 예정"
                content.body = "내일 \(s.name) \(s.amount.formatted())원 결제 예정이야"
                content.sound = .default

                let id = "sub-\(s.uuid)-\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
                let trigger = UNCalendarNotificationTrigger(dateMatching: c, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                count += 1
            }
        }
    }

    /// 구독 모델 → 알림 등록 (설정의 "구독 알림" 스위치를 반영)
    @MainActor
    static func refreshSubscriptions(_ subs: [Subscription]) async {
        let enabled = UserDefaults.standard.bool(forKey: "subNotifyOn")
        let snaps = subs
            .filter { $0.isActive && $0.notifyBefore }
            .map { SubSnapshot(uuid: $0.uuid, name: $0.name, amount: $0.amount,
                               dues: $0.dueDates(from: Date(), count: 4)) }
        await rescheduleSubscriptions(snaps, enabled: enabled)
    }
}
