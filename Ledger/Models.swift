import SwiftUI
import SwiftData

// MARK: - 거래

@Model
final class LedgerEntry {
    var dedupeKey: String          // OCR 원본값으로 만든 키 (수정해도 바꾸지 않음)
    var isWithdrawal: Bool
    var amount: Int
    var memo: String               // 적요
    var date: Date
    var account: String            // 마스킹된 계좌 뒷자리
    var balance: Int?
    var category: String?
    var categoryStatus: String     // "none" / "suggested" / "confirmed"
    var needsReview: Bool
    var originalAmount: Int? = nil     // 금액을 조정했다면 원래 금액 (nil이면 조정 안 함)
    var adjustNote: String? = nil      // 조정 내역 (예: "÷4 −3,000")
    var subscriptionName: String? = nil   // 정기구독으로 인식된 거래면 구독 이름

    init(dedupeKey: String, isWithdrawal: Bool, amount: Int, memo: String, date: Date,
         account: String, balance: Int?, category: String?, categoryStatus: String,
         needsReview: Bool) {
        self.dedupeKey = dedupeKey
        self.isWithdrawal = isWithdrawal
        self.amount = amount
        self.memo = memo
        self.date = date
        self.account = account
        self.balance = balance
        self.category = category
        self.categoryStatus = categoryStatus
        self.needsReview = needsReview
    }
}

// MARK: - 정기구독

enum SubCycle: String, CaseIterable, Identifiable {
    case monthly = "매월", yearly = "매년"
    var id: String { rawValue }
}

@Model
final class Subscription {
    var uuid: String = UUID().uuidString
    var name: String
    var amount: Int
    var cycleRaw: String               // "매월" / "매년"
    var day: Int                       // 결제일 (1~31)
    var month: Int                     // 매년일 때 결제 월 (1~12)
    var categoryName: String?
    var keyword: String                // 적요에 이 글자가 있으면 이 구독으로 인식 (선택)
    var isActive: Bool
    var notifyBefore: Bool

    var cycle: SubCycle { SubCycle(rawValue: cycleRaw) ?? .monthly }

    init(name: String, amount: Int, cycle: SubCycle, day: Int, month: Int,
         categoryName: String?, keyword: String, isActive: Bool, notifyBefore: Bool) {
        self.name = name
        self.amount = amount
        self.cycleRaw = cycle.rawValue
        self.day = day
        self.month = month
        self.categoryName = categoryName
        self.keyword = keyword
        self.isActive = isActive
        self.notifyBefore = notifyBefore
    }

    /// 1년치로 환산한 금액
    var annualAmount: Int { cycle == .monthly ? amount * 12 : amount }

    /// ref(오늘 포함) 이후의 결제 예정일을 count개. 그 달에 해당 날짜가 없으면 말일로 계산.
    func dueDates(from ref: Date, count: Int) -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: ref)
        var result: [Date] = []
        var step = 0
        while result.count < count && step < 40 {
            let base: Date?
            switch cycle {
            case .monthly: base = cal.date(byAdding: .month, value: step, to: today)
            case .yearly:  base = cal.date(byAdding: .year, value: step, to: today)
            }
            step += 1
            guard let b = base else { continue }
            var comps = cal.dateComponents([.year, .month], from: b)
            if cycle == .yearly { comps.month = month }
            comps.day = 1
            guard let first = cal.date(from: comps),
                  let days = cal.range(of: .day, in: .month, for: first)?.count else { continue }
            comps.day = min(day, days)
            if let due = cal.date(from: comps), due >= today { result.append(due) }
        }
        return result
    }

    var nextDue: Date? { dueDates(from: Date(), count: 1).first }

    /// 가져온 거래가 이 구독의 결제인지: 적요 키워드가 맞거나, 금액이 같고 결제 예정일 ±3일 안
    func matches(memo: String, amount txAmount: Int, date: Date) -> Bool {
        guard isActive else { return false }
        if !keyword.isEmpty, memo.contains(keyword) { return true }
        guard txAmount == amount else { return false }
        let cal = Calendar.current
        let day0 = cal.startOfDay(for: date)
        let from = cal.date(byAdding: .day, value: -4, to: day0) ?? day0
        return dueDates(from: from, count: 3).contains {
            abs(cal.dateComponents([.day], from: $0, to: day0).day ?? 99) <= 3
        }
    }
}

// MARK: - 삭제한 거래 기록 (같은 스크린샷을 다시 가져와도 되살아나지 않게)

@Model
final class DeletedKey {
    var key: String

    init(key: String) {
        self.key = key
    }
}

/// 거래를 지우면서 "지웠다"는 기록도 남김
func deleteEntry(_ e: LedgerEntry, ctx: ModelContext) {
    ctx.insert(DeletedKey(key: e.dedupeKey))
    ctx.insert(DeletedKey(key: contentKey(date: e.date, amount: e.originalAmount ?? e.amount,
                                          balance: e.balance)))
    ctx.delete(e)
    try? ctx.save()
}

// MARK: - 분류 규칙 ("이 적요는 앞으로도 이 카테고리")

@Model
final class CategoryRule {
    var keyword: String
    var category: String

    init(keyword: String, category: String) {
        self.keyword = keyword
        self.category = category
    }
}

// MARK: - 카테고리

enum CategoryKind: String { case expense, nonExpense, income }
enum CategoryDirection: String { case out, `in`, both }

@Model
final class CategoryItem {
    var name: String
    var kindRaw: String
    var directionRaw: String
    var symbol: String             // SF Symbol 이름
    var colorHex: String
    var sortOrder: Int

    var kind: CategoryKind { CategoryKind(rawValue: kindRaw) ?? .expense }
    var direction: CategoryDirection { CategoryDirection(rawValue: directionRaw) ?? .both }

    init(name: String, kind: CategoryKind, direction: CategoryDirection,
         symbol: String, colorHex: String, sortOrder: Int) {
        self.name = name
        self.kindRaw = kind.rawValue
        self.directionRaw = direction.rawValue
        self.symbol = symbol
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

private let defaultCategories: [(String, CategoryKind, CategoryDirection, String, String)] = [
    ("식비",               .expense,    .out,  "fork.knife",     "3B82F6"),
    ("편의점·마트·잡화",    .expense,    .out,  "basket",         "FFC107"),
    ("술·유흥",            .expense,    .out,  "wineglass",      "FF9800"),
    ("쇼핑",               .expense,    .out,  "cart",           "F43F5E"),
    ("취미·여가",          .expense,    .out,  "gamecontroller", "A238C8"),
    ("의료·건강·피트니스",  .expense,    .out,  "cross.case",     "10B462"),
    ("주거·통신",          .expense,    .out,  "house",          "14A89D"),
    ("보험·세금·기타금융",  .expense,    .out,  "doc.text",       "6B7685"),
    ("미용",               .expense,    .out,  "sparkles",       "9C27B0"),
    ("교통·자동차",        .expense,    .out,  "car",            "4A90FF"),
    ("여행·숙박",          .expense,    .out,  "airplane",       "17A89E"),
    ("교육",               .expense,    .out,  "graduationcap",  "8E98A8"),
    ("생활",               .expense,    .out,  "sun.max",        "F57C00"),
    ("기부·후원",          .expense,    .out,  "heart",          "F5455C"),
    ("카테고리 없음",       .expense,    .both, "ellipsis",       "6B7685"),
    ("ATM출금",            .nonExpense, .out,  "banknote",       "3B82F6"),
    ("이체",               .nonExpense, .both, "wonsign.circle", "3B82F6"),
    ("급여",               .income,     .in,   "wonsign.square", "00A25F"),
    ("카드대금",           .nonExpense, .out,  "creditcard",     "B14FD8"),
    ("저축·투자",          .nonExpense, .both, "chart.bar",      "1A47A0"),
    ("후불결제대금",        .nonExpense, .out,  "clock",          "8E98A8"),
]

func seedCategoriesIfNeeded(_ ctx: ModelContext) {
    guard ((try? ctx.fetchCount(FetchDescriptor<CategoryItem>())) ?? 0) == 0 else { return }
    for (i, c) in defaultCategories.enumerated() {
        ctx.insert(CategoryItem(name: c.0, kind: c.1, direction: c.2,
                                symbol: c.3, colorHex: c.4, sortOrder: i))
    }
    try? ctx.save()
}

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}
