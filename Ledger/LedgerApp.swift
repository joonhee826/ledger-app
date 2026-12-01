import SwiftUI
import SwiftData

@main
struct LedgerApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: LedgerEntry.self, CategoryRule.self, CategoryItem.self, DeletedKey.self)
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
    var body: some View {
        TabView {
            LedgerListView().tabItem { Label("내역", systemImage: "list.bullet") }
            StatsView().tabItem { Label("통계", systemImage: "chart.pie") }
            ImportView().tabItem { Label("가져오기", systemImage: "square.and.arrow.down") }
        }
        .tint(Theme.accent)
        .fontDesign(.rounded)
    }
}
