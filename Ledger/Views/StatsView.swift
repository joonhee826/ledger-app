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
        let catByName = Dictionary(categories.map { ($0.name, $0) },
                                   uniquingKeysWith: { a, _ in a })

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    monthBar
                    summaryCard(s)
                    if s.byCategory.isEmpty {
                        emptyCard
                    } else {
                        donutCard(s, catByName)
                        categoryCard(s, catByName)
                    }
                    if !s.topMemos.isEmpty { topCard(s) }
                    if let b = s.biggest { biggestCard(b, catByName) }
                    optionsCard
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("통계")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - 조각들

    private var monthBar: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left").padding(10) }
            Spacer()
            Text(month.formatted(.dateTime.year().month(.wide))).font(.headline)
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").padding(10) }
        }
        .padding(.horizontal, 6)
        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
    }

    private func summaryCard(_ s: MonthStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("지출").font(.subheadline).foregroundStyle(.secondary)
            Text("\(s.totalSpent.formatted())원")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .monospacedDigit()

            if s.previousSpent > 0 {
                let diff = s.totalSpent - s.previousSpent
                let up = diff >= 0
                Text("\(up ? "▲" : "▼") 지난달보다 \(abs(diff).formatted())원 \(up ? "더" : "덜") 썼어")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background((up ? Theme.danger : Theme.income).opacity(0.12), in: Capsule())
                    .foregroundStyle(up ? Theme.danger : Theme.income)
            }

            Divider()

            HStack {
                Text("수입").foregroundStyle(.secondary)
                Spacer()
                Text("\(s.totalIncome.formatted())원")
                    .moneyStyle()
                    .foregroundStyle(Theme.income)
            }

            if s.uncategorizedCount > 0 {
                Label("미분류 \(s.uncategorizedCount)건 · \(s.uncategorizedTotal.formatted())원",
                      systemImage: "questionmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .card()
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray").font(.largeTitle).foregroundStyle(.secondary)
            Text("이 달엔 지출 기록이 없어").foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 28)
    }

    private func donutCard(_ s: MonthStats, _ catByName: [String: CategoryItem]) -> some View {
        Chart(s.byCategory) { c in
            SectorMark(angle: .value("금액", c.total),
                       innerRadius: .ratio(0.62), angularInset: 1.5)
                .cornerRadius(4)
                .foregroundStyle(by: .value("카테고리", c.category))
        }
        .chartForegroundStyleScale(
            domain: s.byCategory.map(\.category),
            range: s.byCategory.map { Color(hex: catByName[$0.category]?.colorHex ?? "8E98A8") })
        .chartLegend(.hidden)
        .frame(height: 230)
        .overlay {
            VStack(spacing: 2) {
                Text("총 지출").font(.caption).foregroundStyle(.secondary)
                Text("\(s.totalSpent.formatted())원")
                    .font(.system(.title3, design: .rounded).bold())
                    .monospacedDigit()
            }
        }
        .card()
    }

    private func categoryCard(_ s: MonthStats, _ catByName: [String: CategoryItem]) -> some View {
        VStack(spacing: 18) {
            ForEach(s.byCategory) { c in
                let cat = catByName[c.category]
                let hex = cat?.colorHex ?? "8E98A8"
                NavigationLink {
                    CategoryDetailView(categoryName: c.category, month: month, included: included)
                } label: {
                    HStack(spacing: 12) {
                        CategoryBadge(symbol: cat?.symbol ?? "ellipsis", colorHex: hex)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(c.category).foregroundStyle(.primary)
                                Spacer()
                                Text("\(c.total.formatted())원")
                                    .moneyStyle()
                                    .foregroundStyle(.primary)
                            }
                            ProgressView(value: c.ratio).tint(Color(hex: hex))
                            Text(c.ratio.formatted(.percent.precision(.fractionLength(0))))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func topCard(_ s: MonthStats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("가장 많이 쓴 곳 TOP 5").font(.headline)
            ForEach(Array(s.topMemos.enumerated()), id: \.element.id) { i, m in
                HStack(spacing: 12) {
                    Text("\(i + 1)")
                        .font(.footnote.bold())
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Theme.accent.opacity(1 - Double(i) * 0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.memo.isEmpty ? "(적요 없음)" : m.memo)
                        Text("\(m.count)회").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(m.total.formatted())원").moneyStyle()
                }
            }
        }
        .card()
    }

    private func biggestCard(_ b: LedgerEntry, _ catByName: [String: CategoryItem]) -> some View {
        let cat = catByName[b.category ?? "카테고리 없음"]
        return VStack(alignment: .leading, spacing: 12) {
            Text("가장 큰 지출").font(.headline)
            HStack(spacing: 12) {
                CategoryBadge(symbol: cat?.symbol ?? "ellipsis", colorHex: cat?.colorHex ?? "8E98A8")
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.memo.isEmpty ? "(적요 없음)" : b.memo)
                    Text(b.date.formatted(.dateTime.month().day().hour().minute()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(b.amount.formatted())원").moneyStyle()
            }
        }
        .card()
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("ATM 현금 인출을 지출에 포함", isOn: $includeCash)
            Toggle("카드대금을 지출에 포함", isOn: $includeCardBill)
            Text("이체, 저축·투자, 후불결제대금은 자동으로 지출에서 빠져.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .tint(Theme.accent)
        .card()
    }

    private func shift(_ n: Int) {
        month = Calendar.current.date(byAdding: .month, value: n, to: month) ?? month
    }
}
