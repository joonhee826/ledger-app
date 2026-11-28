import SwiftUI
import SwiftData

struct EditEntryView: View {
    @Bindable var entry: LedgerEntry
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var remember = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(entry.isWithdrawal ? "출금" : "입금").foregroundStyle(.secondary)
                        TextField("금액", value: $entry.amount, format: .number)
                            .keyboardType(.numberPad)
                        Text("원")
                    }
                    DatePicker("일시", selection: $entry.date)
                    TextField("적요", text: $entry.memo)
                }
                Section("카테고리") {
                    NavigationLink {
                        CategoryPicker(isWithdrawal: entry.isWithdrawal, selection: $entry.category)
                    } label: {
                        Text(entry.category ?? "선택")
                    }
                    Toggle("이 적요는 앞으로도 이 카테고리", isOn: $remember)
                        .disabled(entry.category == nil || entry.memo.isEmpty)
                }
            }
            .navigationTitle("거래 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("완료", action: finish) }
        }
    }

    private func finish() {
        if let cat = entry.category {
            entry.categoryStatus = "confirmed"
            if remember, !entry.memo.isEmpty {
                upsertRule(keyword: entry.memo, category: cat, ctx: ctx)
                applyRuleToExisting(keyword: entry.memo, category: cat,
                                    isWithdrawal: entry.isWithdrawal, ctx: ctx)
            }
        }
        try? ctx.save()
        dismiss()
    }
}
