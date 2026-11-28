import SwiftUI
import SwiftData

/// 저장 전에 OCR 결과를 눈으로 확인/수정하는 화면
struct ReviewView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var batches: [DraftBatch]

    init(batches: [DraftBatch]) {
        _batches = State(initialValue: batches)
    }

    var body: some View {
        NavigationStack {
            List {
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

                ctx.insert(LedgerEntry(
                    dedupeKey: key, isWithdrawal: e.isWithdrawal, amount: e.amount,
                    memo: e.memo, date: e.date, account: e.account, balance: e.balance,
                    category: e.category,
                    categoryStatus: e.remember ? "confirmed" : e.categoryStatus,
                    needsReview: false))                      // 사용자가 확인했으니 해제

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
    }

    private var categoryLabel: String {
        guard let c = entry.category else { return "카테고리 선택" }
        return entry.categoryStatus == "suggested" ? "\(c) · AI 추천 (탭해서 변경)" : c
    }
}
