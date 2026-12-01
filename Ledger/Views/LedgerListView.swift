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
    var outTotal: Int { items.filter { $0.isWithdrawal }.reduce(0) { $0 + $1.amount } }
}

struct LedgerListView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query private var categories: [CategoryItem]
    @Environment(\.modelContext) private var ctx

    @State private var filter: ListFilter = .all
    @State private var searchText = ""
    @State private var dateFrom: Date?
    @State private var dateTo: Date?
    @State private var showDateFilter = false
    @State private var editing: LedgerEntry?
    @State private var pendingDelete: LedgerEntry?
    @State private var confirmApprove = false

    private var dateFilterActive: Bool { dateFrom != nil || dateTo != nil }

    private var filtered: [LedgerEntry] {
        let cal = Calendar.current
        var list = entries

        switch filter {
        case .all:       break
        case .needs:     list = list.filter { $0.category == nil }
        case .suggested: list = list.filter { $0.categoryStatus == "suggested" }
        }

        if let from = dateFrom {
            let start = cal.startOfDay(for: from)
            list = list.filter { $0.date >= start }
        }
        if let to = dateTo {
            let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: to)) ?? .distantFuture
            list = list.filter { $0.date < end }
        }

        let q = searchText.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            list = list.filter {
                $0.memo.localizedCaseInsensitiveContains(q)
                    || ($0.category ?? "").localizedCaseInsensitiveContains(q)
            }
        }
        return list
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

    private var summary: String {
        let out = filtered.filter { $0.isWithdrawal }.reduce(0) { $0 + $1.amount }
        let inn = filtered.filter { !$0.isWithdrawal }.reduce(0) { $0 + $1.amount }
        return "\(filtered.count)건 · 출금 \(out.formatted())원 · 입금 \(inn.formatted())원"
    }

    private var rangeText: String {
        let f = Date.FormatStyle().year().month().day()
        let a = dateFrom.map { $0.formatted(f) } ?? "처음"
        let b = dateTo.map { $0.formatted(f) } ?? "오늘까지"
        return "\(a) ~ \(b)"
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

                if dateFilterActive {
                    HStack {
                        Label(rangeText, systemImage: "calendar")
                            .font(.subheadline)
                        Spacer()
                        Button("지우기") { dateFrom = nil; dateTo = nil }
                            .buttonStyle(.borderless)
                    }
                }

                if !entries.isEmpty {
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                }

                if entries.isEmpty {
                    Text("아직 거래가 없어. '가져오기' 탭에서 스크린샷을 불러와봐.")
                        .foregroundStyle(.secondary)
                } else if filtered.isEmpty {
                    Text("조건에 맞는 거래가 없어").foregroundStyle(.secondary)
                }

                ForEach(groups) { group in
                    Section {
                        ForEach(group.items) { e in
                            LedgerRow(entry: e, category: item(named: e.category))
                                .contentShape(Rectangle())
                                .onTapGesture { editing = e }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) { pendingDelete = e } label: {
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
                    } header: {
                        HStack {
                            Text(group.day.formatted(.dateTime.month().day().weekday()))
                            Spacer()
                            if group.outTotal > 0 {
                                Text("−\(group.outTotal.formatted())원").monospacedDigit()
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "적요나 카테고리 검색")
            .navigationTitle("거래 내역")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: csv)        // 백업용: 텍스트(CSV)로 내보내기
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showDateFilter = true } label: {
                        Image(systemName: "calendar")
                            .foregroundStyle(dateFilterActive ? Color.blue : Color.primary)
                    }
                    if suggestedCount > 0 {
                        Button("AI 승인 (\(suggestedCount))") { confirmApprove = true }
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
        .sheet(isPresented: $showDateFilter) {
            DateFilterSheet(from: $dateFrom, to: $dateTo)
        }
        .confirmationDialog(
            "이 거래를 삭제할까?",
            isPresented: Binding(get: { pendingDelete != nil },
                                 set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                if let e = pendingDelete { deleteEntry(e, ctx: ctx) }
                pendingDelete = nil
            }
            Button("취소", role: .cancel) { pendingDelete = nil }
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
        var lines = ["일시,구분,금액,적요,카테고리,잔액,원래금액,조정"]
        for e in entries.sorted(by: { $0.date < $1.date }) {
            lines.append([f.string(from: e.date),
                          e.isWithdrawal ? "출금" : "입금",
                          String(e.amount),
                          q(e.memo),
                          q(e.category ?? ""),
                          e.balance.map(String.init) ?? "",
                          e.originalAmount.map(String.init) ?? "",
                          q(e.adjustNote ?? "")].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - 날짜 검색 시트

struct DateFilterSheet: View {
    @Binding var from: Date?
    @Binding var to: Date?
    @Environment(\.dismiss) private var dismiss
    @State private var f: Date
    @State private var t: Date

    init(from: Binding<Date?>, to: Binding<Date?>) {
        _from = from
        _to = to
        _f = State(initialValue: from.wrappedValue ?? Date())
        _t = State(initialValue: to.wrappedValue ?? Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("빠른 선택") {
                    HStack {
                        Button("오늘") { setRange(.day) }
                        Button("이번 주") { setRange(.weekOfYear) }
                        Button("이번 달") { setRange(.month) }
                        Button("지난달") { setRange(.month, offset: -1) }
                    }
                    .buttonStyle(.bordered)
                }
                Section("직접 선택") {
                    DatePicker("시작일", selection: $f, displayedComponents: .date)
                    DatePicker("종료일", selection: $t, in: f..., displayedComponents: .date)
                }
                Section {
                    Button("이 기간으로 검색") {
                        from = f
                        to = t
                        dismiss()
                    }
                    Button("기간 필터 지우기", role: .destructive) {
                        from = nil
                        to = nil
                        dismiss()
                    }
                }
            }
            .navigationTitle("날짜 검색")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            }
            .onChange(of: f) {
                if t < f { t = f }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func setRange(_ comp: Calendar.Component, offset: Int = 0) {
        let cal = Calendar.current
        let base = cal.date(byAdding: comp, value: offset, to: Date()) ?? Date()
        if let iv = cal.dateInterval(of: comp, for: base) {
            f = iv.start
            t = cal.date(byAdding: .day, value: -1, to: iv.end) ?? iv.end
        }
    }
}

// MARK: - 행

struct LedgerRow: View {
    let entry: LedgerEntry
    let category: CategoryItem?

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(symbol: category?.symbol ?? "questionmark",
                          colorHex: category?.colorHex ?? "8E98A8")
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.memo.isEmpty ? "(적요 없음)" : entry.memo)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(entry.category ?? "분류 필요") · \(entry.date.formatted(date: .omitted, time: .shortened))")
                    if entry.categoryStatus == "suggested" {
                        Text("· AI 추천").foregroundStyle(Theme.accent)
                    }
                    if let n = entry.subscriptionName {
                        Text("· 구독 \(n)").foregroundStyle(Theme.accent)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let o = entry.originalAmount {
                    Text("원래 \(o.formatted())원 · \(entry.adjustNote ?? "")")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
            Text("\(entry.isWithdrawal ? "−" : "+")\(entry.amount.formatted())원")
                .moneyStyle()
                .foregroundStyle(entry.isWithdrawal ? Color.primary : Theme.income)
        }
        .padding(.vertical, 2)
    }
}
