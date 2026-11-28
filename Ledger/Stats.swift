import Foundation

struct CategoryTotal: Identifiable {
    var id: String { category }
    let category: String
    let total: Int
    let ratio: Double
}

struct MemoTotal: Identifiable {
    var id: String { memo }
    let memo: String
    let total: Int
    let count: Int
}

struct MonthStats {
    var totalSpent = 0
    var totalIncome = 0
    var previousSpent = 0
    var byCategory: [CategoryTotal] = []
    var topMemos: [MemoTotal] = []
    var biggest: LedgerEntry?
    var uncategorizedCount = 0
    var uncategorizedTotal = 0
}

/// includedNonExpense: "지출 아님" 카테고리 중 지출로 셀 것 (예: ATM출금, 카드대금)
func computeStats(_ entries: [LedgerEntry], categories: [CategoryItem],
                  month: Date, includedNonExpense: Set<String>) -> MonthStats {
    let cal = Calendar.current
    let prev = cal.date(byAdding: .month, value: -1, to: month) ?? month
    let kindByName = Dictionary(categories.map { ($0.name, $0.kind) },
                                uniquingKeysWith: { a, _ in a })

    func inMonth(_ e: LedgerEntry, _ m: Date) -> Bool {
        cal.isDate(e.date, equalTo: m, toGranularity: .month)
    }
    func isSpending(_ e: LedgerEntry) -> Bool {
        guard e.isWithdrawal else { return false }
        guard let name = e.category else { return true }       // 미분류는 일단 지출 (경고 표시)
        if includedNonExpense.contains(name) { return true }
        return (kindByName[name] ?? .expense) == .expense
    }
    func isIncome(_ e: LedgerEntry) -> Bool {
        guard !e.isWithdrawal else { return false }
        guard let name = e.category else { return true }
        return (kindByName[name] ?? .income) != .nonExpense    // 이체, 저축·투자 입금은 수입 아님
    }
    func sum(_ list: [LedgerEntry]) -> Int { list.reduce(0) { $0 + $1.amount } }

    let spent = entries.filter { isSpending($0) && inMonth($0, month) }

    var s = MonthStats()
    s.totalSpent = sum(spent)
    s.totalIncome = sum(entries.filter { isIncome($0) && inMonth($0, month) })
    s.previousSpent = sum(entries.filter { isSpending($0) && inMonth($0, prev) })
    s.biggest = spent.max { $0.amount < $1.amount }

    let uncategorized = spent.filter { $0.category == nil }
    s.uncategorizedCount = uncategorized.count
    s.uncategorizedTotal = sum(uncategorized)

    let total = s.totalSpent
    s.byCategory = Dictionary(grouping: spent) { $0.category ?? "카테고리 없음" }
        .map { CategoryTotal(category: $0.key, total: sum($0.value),
                             ratio: total == 0 ? 0 : Double(sum($0.value)) / Double(total)) }
        .sorted { $0.total > $1.total }

    s.topMemos = Array(
        Dictionary(grouping: spent) { $0.memo }
            .map { MemoTotal(memo: $0.key, total: sum($0.value), count: $0.value.count) }
            .sorted { $0.total > $1.total }
            .prefix(5)
    )
    return s
}
