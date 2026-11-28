import SwiftUI
import SwiftData
import PhotosUI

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
