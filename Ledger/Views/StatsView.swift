import SwiftUI
import SwiftData
import Charts

struct StatsView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query private var categories: [CategoryItem]
    @State private var month = Date()
    @State private var includeCash = false        // ATM 인출은 기본 제외
    @State private var includeCardBill = true     // 카드대금은 기본 포함 (카드 개별 내역이 없으니까)

    private var included: Set<String> {
        var s = Set<String>()
        if includeCash { s.insert("ATM출금") }
        if includeCardBill { s.insert("카드대금") }
        return s
    }

    var body: some View {
        let s = computeStats(entries, categories: categories, month: month,
                             includedNonExpense: included)
        let colorByName = Dictionary(categories.map { ($0.name, Color(hex: $0.colorHex)) },
                                     uniquingKeysWith: { a, _ in a })

        NavigationStack {
            List {
                Section { header(s) }

                Section("카테고리별") {
                    if s.byCategory.isEmpty {
                        Text("이 달엔 지출 기록이 없어").foregroundStyle(.secondary)
                    } else {
                        Chart(s.byCategory) { c in
                            SectorMark(angle: .value("금액", c.total),
                                       innerRadius: .ratio(0.6), angularInset: 1.5)
                                .foregroundStyle(by: .value("카테고리", c.category))
                        }
                        .chartForegroundStyleScale(
                            domain: s.byCategory.map(\.category),
                            range: s.byCategory.map { colorByName[$0.category] ?? Color.gray })
                        .frame(height: 220)

                        ForEach(s.byCategory) { c in
                            NavigationLink {
                                CategoryDetailView(categoryName: c.category, month: month,
                                                   included: included)
                            } label: {
                                HStack {
                                    Text(c.category)
                                    Spacer()
                                    Text("\(c.total.formatted())원")
                                    Text(c.ratio.formatted(.percent.precision(.fractionLength(0))))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 44, alignment: .trailing)
                                }
                            }
                        }
                    }
                }

                if !s.topMemos.isEmpty {
                    Section("가장 많이 쓴 곳 TOP 5") {
                        ForEach(Array(s.topMemos.enumerated()), id: \.element.id) { i, m in
                            HStack {
                                Text("\(i + 1)").bold().frame(width: 24)
                                VStack(alignment: .leading) {
                                    Text(m.memo.isEmpty ? "(적요 없음)" : m.memo)
                                    Text("\(m.count)회").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(m.total.formatted())원")
                            }
                        }
                    }
                }

                if let b = s.biggest {
                    Section("가장 큰 지출 (한 건)") {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(b.memo.isEmpty ? "(적요 없음)" : b.memo)
                                Text(b.date.formatted(.dateTime.month().day().hour().minute()))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(b.amount.formatted())원").bold()
                        }
                    }
                }

                Section {
                    Toggle("ATM 현금 인출을 지출에 포함", isOn: $includeCash)
                    Toggle("카드대금을 지출에 포함", isOn: $includeCardBill)
                } footer: {
                    Text("이체, 저축·투자, 후불결제대금은 자동으로 지출에서 빠져.")
                }
            }
            .navigationTitle("통계")
        }
    }

    private func header(_ s: MonthStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text(month.formatted(.dateTime.year().month(.wide))).font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
            }
            .buttonStyle(.borderless)

            Text("\(s.totalSpent.formatted())원").font(.largeTitle.bold())

            if s.previousSpent > 0 {
                let diff = s.totalSpent - s.previousSpent
                Text("지난달보다 \(abs(diff).formatted())원 \(diff >= 0 ? "더" : "덜") 썼어")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text("수입 \(s.totalIncome.formatted())원")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if s.uncategorizedCount > 0 {
                Label("미분류 \(s.uncategorizedCount)건 · \(s.uncategorizedTotal.formatted())원",
                      systemImage: "questionmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func shift(_ n: Int) {
        month = Calendar.current.date(byAdding: .month, value: n, to: month) ?? month
    }
}
