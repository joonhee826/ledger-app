import SwiftUI
import SwiftData
import PhotosUI

/// 어떤 코드 버전이 폰에 깔려 있는지 눈으로 확인하기 위한 표시 (기능을 바꿀 때마다 같이 바꿈)
private let codeTag = "alerts-v4"

struct ImportView: View {
    @Environment(\.modelContext) private var ctx
    @State private var picks: [PhotosPickerItem] = []
    @State private var batches: [DraftBatch] = []
    @State private var showReview = false
    @State private var isWorking = false
    @State private var message: String?

    @State private var useFixedDate = false
    @State private var fixedDate = Date()
    @State private var overrideAll = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    dateCard

                    PhotosPicker(selection: $picks, maxSelectionCount: 20, matching: .screenshots) {
                        Label("스크린샷 가져오기", systemImage: "photo.on.rectangle")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Theme.accent,
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    .disabled(isWorking)

                    if isWorking { ProgressView("읽는 중…") }
                    if let message { Text(message).foregroundStyle(.orange) }

                    Text(versionText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("가져오기")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: picks) { _, items in
                guard !items.isEmpty else { return }
                Task { await run(items) }
            }
            .fullScreenCover(isPresented: $showReview) {
                ReviewView(batches: batches)
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "text.viewfinder")
                .font(.system(size: 34, weight: .semibold))
            Text("스크린샷으로 한 번에 정리")
                .font(.title3.bold())
            Text("국민은행 앱 알림함을 캡처해서 골라줘. 스크롤하면서 찍을 땐 2~3건씩 겹치게 찍으면, 겹친 건 자동으로 걸러져.")
                .font(.subheadline)
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            LinearGradient(colors: [Color(hex: "4F6BED"), Color(hex: "7C52FA")],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }

    private var dateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $useFixedDate) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("날짜 직접 지정").font(.headline)
                    Text("스크린샷에서 날짜 줄이 잘렸을 때 쓸 날짜야")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(Theme.accent)

            if useFixedDate {
                DatePicker("날짜", selection: $fixedDate, displayedComponents: .date)

                Picker("적용 범위", selection: $overrideAll) {
                    Text("날짜 못 읽은 거래만").tag(false)
                    Text("모든 거래").tag(true)
                }
                .pickerStyle(.segmented)

                Text(overrideAll
                     ? "스크린샷에 날짜가 보여도 전부 이 날짜로 넣어."
                     : "날짜 줄이 보이는 거래는 그 날짜를 쓰고, 날짜가 안 보이는 거래만 이 날짜로 넣어.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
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
        batches = await buildBatches(from: items, ctx: ctx,
                                     fixedDate: useFixedDate ? fixedDate : nil,
                                     overrideAll: overrideAll)
        picks = []
        isWorking = false
        if batches.isEmpty {
            message = "스크린샷을 읽지 못했어."
        } else {
            showReview = true
        }
    }
}
