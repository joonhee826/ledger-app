import SwiftUI
import SwiftData

/// 저장 전에 OCR 결과를 눈으로 확인/수정하는 화면
struct ReviewView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var batches: [DraftBatch]
    @State private var bulkDate = Date()

    init(batches: [DraftBatch]) {
        _batches = State(initialValue: batches)
    }

    /// 날짜 줄을 못 읽어서 오늘 날짜로 넣어둔 거래 수
    private var guessedCount: Int {
        batches.flatMap(\.entries).filter { $0.dateGuessed && !$0.isDuplicate }.count
    }

    var body: some View {
        NavigationStack {
            List {
                if guessedCount > 0 {
                    Section {
                        DatePicker("날짜", selection: $bulkDate, displayedComponents: .date)
                        Button("날짜를 못 읽은 \(guessedCount)건에 이 날짜 적용", action: applyBulkDate)
                    } header: {
                        Text("날짜 확인")
                    } footer: {
                        Text("스크린샷 위쪽이 잘려서 날짜 줄이 안 보인 거래는 오늘 날짜로 들어가 있어. 여기서 한 번에 바꿀 수 있어.")
                    }
                }

                ForEach($batches) { $batch in
                    Section {
                        if batch.entries.isEmpty {
                            Text("거래를 못 찾았어. 아래 원문을 확인해봐.")
                                .foregroundStyle(.orange)
                        }
                        ForEach($batch.entries) { $e in
                            DraftRow(entry: $e)
                        }
                        DisclosureGroup("OCR 원문 보기") {
                            Text(batch.rawRows.joined(separator: "\n"))
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                    } header: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(uiImage: batch.image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 180)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Text("인식된 거래 \(batch.entries.count)건 (스크린샷이랑 건수 비교해봐)")
                        }
                        .textCase(nil)
                    }
                }
            }
            .navigationTitle("맞는지 확인")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("저장", action: save) }
            }
        }
    }

    /// 날짜를 못 읽은 거래에 고른 날짜를 한 번에 적용 (시:분은 그대로)
    private func applyBulkDate() {
        let cal = Calendar.current
        let day = cal.dateComponents([.year, .month, .day], from: bulkDate)
        for i in batches.indices {
            for j in batches[i].entries.indices where batches[i].entries[j].dateGuessed {
                let t = cal.dateComponents([.hour, .minute], from: batches[i].entries[j].date)
                var c = day
                c.hour = t.hour
                c.minute = t.minute
                if let nd = cal.date(from: c) {
                    batches[i].entries[j].date = nd
                    batches[i].entries[j].dateGuessed = false
                }
            }
        }
    }

    private func save() {
        var seen = Set<String>()
        for b in batches {
            for e in b.entries where e.include {
                let key = e.originalKey                       // 수정값이 아니라 OCR 원본 기준
                if seen.contains(key) { continue }
                let inDB = (try? ctx.fetchCount(FetchDescriptor<LedgerEntry>(
                    predicate: #Predicate { $0.dedupeKey == key }))) ?? 0
                if inDB > 0 { continue }
                seen.insert(key)

                let saved = LedgerEntry(
                    dedupeKey: key, isWithdrawal: e.isWithdrawal, amount: e.amount,
                    memo: e.memo, date: e.date, account: e.account, balance: e.balance,
                    category: e.category,
                    categoryStatus: e.remember ? "confirmed" : e.categoryStatus,
                    needsReview: false)                       // 사용자가 확인했으니 해제
                saved.subscriptionName = e.subscriptionName
                ctx.insert(saved)

                if e.remember, let cat = e.category, !e.memo.isEmpty {
                    upsertRule(keyword: e.memo, category: cat, ctx: ctx)
                    applyRuleToExisting(keyword: e.memo, category: cat,
                                        isWithdrawal: e.isWithdrawal, ctx: ctx)
                }
            }
        }
        try? ctx.save()
        dismiss()
    }
}

struct DraftRow: View {
    @Binding var entry: DraftEntry
    @State private var showPicker = false

    var body: some View {
        HStack(alignment: .top) {
            Toggle("", isOn: $entry.include)
                .labelsHidden()
                .disabled(entry.isDuplicate)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(entry.isWithdrawal ? "−" : "+").font(.title3.bold())
                    TextField("금액", value: $entry.amount, format: .number)
                        .keyboardType(.numberPad)
                        .font(.title3.bold())
                    Text("원")
                }
                DatePicker("", selection: $entry.date).labelsHidden()
                TextField("적요", text: $entry.memo).foregroundStyle(.secondary)

                Button { showPicker = true } label: {
                    Text(categoryLabel).font(.caption)
                }
                .buttonStyle(.borderless)

                if entry.category != nil, !entry.fromRule, !entry.memo.isEmpty {
                    Toggle("이 적요는 앞으로도 이 카테고리", isOn: $entry.remember)
                        .font(.caption)
                }
                if entry.isDuplicate {
                    Label("이미 저장했거나 삭제한 거래", systemImage: "checkmark.circle").font(.caption)
                }
                if let n = entry.subscriptionName {
                    Label("정기구독 · \(n)", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                }
                if entry.dateGuessed {
                    Label("날짜 줄을 못 읽어서 오늘로 넣었어. 확인!", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if entry.needsReview {
                    Label("잔액이 안 맞아. 숫자 확인!", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            NavigationStack {
                CategoryPicker(isWithdrawal: entry.isWithdrawal, selection: $entry.category)
            }
        }
        .onChange(of: entry.category) {
            entry.categoryStatus = "confirmed"      // 직접 고르면 확정
            entry.fromRule = false
        }
        .onChange(of: entry.date) {
            entry.dateGuessed = false               // 날짜를 직접 만지면 확인한 걸로 침
        }
    }

    private var categoryLabel: String {
        guard let c = entry.category else { return "카테고리 선택" }
        return entry.categoryStatus == "suggested" ? "\(c) · AI 추천 (탭해서 변경)" : c
    }
}
