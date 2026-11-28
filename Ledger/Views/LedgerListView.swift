import SwiftUI
import SwiftData

enum ListFilter: String, CaseIterable, Identifiable {
    case all = "전체", needs = "분류 필요", suggested = "AI 추천"
    var id: String { rawValue }
}

struct DayGroup: Identifiable {
    let day: Date
    let items: [LedgerEntry]
    var id: Date { day }
}

struct LedgerListView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query private var categories: [CategoryItem]
    @Environment(\.modelContext) private var ctx
    @State private var filter: ListFilter = .all
    @State private var editing: LedgerEntry?
    @State private var confirmApprove = false

    private var filtered: [LedgerEntry] {
        switch filter {
        case .all:       return entries
        case .needs:     return entries.filter { $0.category == nil }
        case .suggested: return entries.filter { $0.categoryStatus == "suggested" }
        }
    }

    private var suggestedCount: Int {
        entries.filter { $0.categoryStatus == "suggested" }.count
    }

    private var groups: [DayGroup] {
        let cal = Calendar.current
        return Dictionary(grouping: filtered) { cal.startOfDay(for: $0.date) }
            .map { DayGroup(day: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    private func item(named name: String?) -> CategoryItem? {
        guard let name else { return nil }
        return categories.first { $0.name == name }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("필터", selection: $filter) {
                    ForEach(ListFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)

                if entries.isEmpty {
                    Text("아직 거래가 없어. '가져오기' 탭에서 스크린샷을 불러와봐.")
                        .foregroundStyle(.secondary)
                }

                ForEach(groups) { group in
                    Section(group.day.formatted(.dateTime.month().day().weekday())) {
                        ForEach(group.items) { e in
                            LedgerRow(entry: e, category: item(named: e.category))
                                .contentShape(Rectangle())
                                .onTapGesture { editing = e }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        ctx.delete(e)
                                        try? ctx.save()
                                    } label: {
                                        Label("삭제", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    if e.categoryStatus == "suggested" {
                                        Button {
                                            e.categoryStatus = "confirmed"
                                            try? ctx.save()
                                        } label: {
                                            Label("승인", systemImage: "checkmark")
                                        }
                                        .tint(.green)
                                    }
                                }
                        }
                    }
                }
            }
            .navigationTitle("거래 내역")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: csv)        // 백업용: 텍스트(CSV)로 내보내기
                }
                if suggestedCount > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("AI 추천 모두 승인 (\(suggestedCount))") { confirmApprove = true }
                    }
                }
            }
            .confirmationDialog("AI가 추천한 \(suggestedCount)건을 모두 확정할까?",
                                isPresented: $confirmApprove, titleVisibility: .visible) {
                Button("모두 승인") { approveAll() }
                Button("취소", role: .cancel) {}
            }
            .sheet(item: $editing) { EditEntryView(entry: $0) }
        }
    }

    private func approveAll() {
        for e in entries where e.categoryStatus == "suggested" { e.categoryStatus = "confirmed" }
        try? ctx.save()
    }

    private var csv: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["일시,구분,금액,적요,카테고리,잔액"]
        for e in entries.sorted(by: { $0.date < $1.date }) {
            lines.append([f.string(from: e.date),
                          e.isWithdrawal ? "출금" : "입금",
                          String(e.amount),
                          q(e.memo),
                          q(e.category ?? ""),
                          e.balance.map(String.init) ?? ""].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }
}

struct LedgerRow: View {
    let entry: LedgerEntry
    let category: CategoryItem?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: category?.symbol ?? "questionmark")
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color(hex: category?.colorHex ?? "8E98A8"),
                            in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.memo.isEmpty ? "(적요 없음)" : entry.memo)
                HStack(spacing: 4) {
                    Text(entry.category ?? "분류 필요")
                    if entry.categoryStatus == "suggested" {
                        Text("· AI 추천").foregroundStyle(.blue)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(entry.isWithdrawal ? "−" : "+")\(entry.amount.formatted())원")
                .foregroundStyle(entry.isWithdrawal ? Color.primary : Color.blue)
        }
    }
}
