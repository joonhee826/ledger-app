import SwiftUI
import SwiftData
import PhotosUI

/// 어떤 코드 버전이 폰에 깔려 있는지 눈으로 확인하기 위한 표시 (기능을 바꿀 때마다 같이 바꿈)
private let codeTag = "features-v2"

struct ImportView: View {
    @Environment(\.modelContext) private var ctx
    @State private var picks: [PhotosPickerItem] = []
    @State private var batches: [DraftBatch] = []
    @State private var showReview = false
    @State private var isWorking = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 56))
                    .foregroundStyle(.blue)
                Text("국민은행 앱 알림함 스크린샷을 골라줘")
                    .font(.headline)
                Text("스크롤하면서 찍을 땐 화면이 2~3건 겹치게 찍어. 겹친 건 자동으로 걸러져.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                PhotosPicker(selection: $picks, maxSelectionCount: 20, matching: .screenshots) {
                    Label("스크린샷 가져오기", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)

                if isWorking { ProgressView("읽는 중…") }
                if let message { Text(message).foregroundStyle(.orange) }

                Spacer().frame(height: 24)
                Text(versionText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("가져오기")
            .onChange(of: picks) { _, items in
                guard !items.isEmpty else { return }
                Task { await run(items) }
            }
            .fullScreenCover(isPresented: $showReview) {
                ReviewView(batches: batches)
            }
        }
    }

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "v\(v) · 빌드 \(b) · 코드 \(codeTag)"
    }

    @MainActor
    private func run(_ items: [PhotosPickerItem]) async {
        isWorking = true
        message = nil
        batches = await buildBatches(from: items, ctx: ctx)
        picks = []
        isWorking = false
        if batches.isEmpty {
            message = "스크린샷을 읽지 못했어."
        } else {
            showReview = true
        }
    }
}
