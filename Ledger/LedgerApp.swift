import SwiftUI
import SwiftData

@main
struct LedgerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: LedgerEntry.self, CategoryRule.self,
                                           CategoryItem.self, DeletedKey.self, Subscription.self)
        } catch {
            // 모델을 바꾼 뒤 열리지 않으면 앱을 지우고 다시 설치해야 해요 (개발 중에만)
            fatalError("DB를 열지 못했어요: \(error)")
        }
        seedCategoriesIfNeeded(ModelContext(container))
    }

    var body: some Scene {
        WindowGroup { ContentView() }
            .modelContainer(container)
    }
}

struct ContentView: View {
    @ObservedObject private var router = Router.shared
    @Environment(\.scenePhase) private var scenePhase
    @Query private var subs: [Subscription]

    /// 구독이 추가/수정/삭제되면 값이 바뀌어서 알림을 다시 등록하는 신호로 씀
    private var subsSignature: String {
        subs.map { "\($0.uuid)|\($0.name)|\($0.amount)|\($0.cycleRaw)|\($0.day)|\($0.month)|\($0.isActive)|\($0.notifyBefore)" }
            .joined(separator: ";")
    }

    var body: some View {
        TabView(selection: $router.tab) {
            LedgerListView().tabItem { Label("내역", systemImage: "list.bullet") }.tag(0)
            StatsView().tabItem { Label("통계", systemImage: "chart.pie") }.tag(1)
            ImportView().tabItem { Label("가져오기", systemImage: "square.and.arrow.down") }.tag(2)
            SettingsView().tabItem { Label("설정", systemImage: "gearshape") }.tag(3)
        }
        .tint(Theme.accent)
        .fontDesign(.rounded)
        .task { await bootstrapNotifications() }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                Task { await NotificationManager.refreshSubscriptions(subs) }
            }
        }
        .onChange(of: subsSignature) {
            Task { await NotificationManager.refreshSubscriptions(subs) }
        }
    }

    private func bootstrapNotifications() async {
        if await NotificationManager.status() == .notDetermined {
            _ = await NotificationManager.requestPermission()
        }
        await NotificationManager.rescheduleDaily()
        await NotificationManager.refreshSubscriptions(subs)
    }
}
