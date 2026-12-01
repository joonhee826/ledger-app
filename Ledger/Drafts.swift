import SwiftUI
import SwiftData
import PhotosUI

/// 저장 전 "검토 화면"에서 쓰는 임시 거래
struct DraftEntry: Identifiable {
    let id = UUID()
    var isWithdrawal: Bool
    var amount: Int
    var memo: String
    var date: Date
    var account: String
    var balance: Int
    var category: String?
    var categoryStatus: String        // "none" / "suggested" / "confirmed"
    var needsReview: Bool             // 잔액 체인 불일치
    var isDuplicate = false
    var include = true
    var originalKey = ""              // OCR 원본값 기준 중복 키 (수정해도 유지)
    var fromRule = false
    var remember = false              // "앞으로도 이 카테고리"
    var dateGuessed = false           // 날짜 줄을 못 읽어서 추정한 날짜
    var subscriptionName: String?     // 정기구독으로 인식된 경우 구독 이름
}

struct DraftBatch: Identifiable {
    let id = UUID()
    let image: UIImage
    var entries: [DraftEntry]
    let rawRows: [String]             // OCR 원문 (확인/디버깅용)
}

/// 중복 판정 키: 시:분 + 금액 + 잔액. 날짜는 일부러 뺐어.
/// (날짜 줄이 잘리거나 사용자가 날짜를 바꿔도 같은 거래로 알아보도록)
func contentKey(date: Date, amount: Int, balance: Int?) -> String {
    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
    return "\(c.hour ?? 0):\(c.minute ?? 0)|\(amount)|\(balance ?? -1)"
}

func dedupeKey(_ e: DraftEntry) -> String {
    contentKey(date: e.date, amount: e.amount, balance: e.balance)
}

/// 스크린샷 → OCR → 파싱 → (중복 표시, 규칙/AI 분류). 여기서는 저장하지 않음.
/// fixedDate: 사용자가 직접 지정한 날짜. overrideAll이면 모든 거래에, 아니면 날짜를 못 읽은 거래에만 적용.
@MainActor
func buildBatches(from items: [PhotosPickerItem], ctx: ModelContext,
                  fixedDate: Date? = nil, overrideAll: Bool = false) async -> [DraftBatch] {
    let rules = (try? ctx.fetch(FetchDescriptor<CategoryRule>())) ?? []
    let cats = (try? ctx.fetch(FetchDescriptor<CategoryItem>())) ?? []
    let allowed = cats
        .filter { $0.kind == .expense && $0.name != "카테고리 없음" }
        .sorted { $0.sortOrder < $1.sortOrder }
        .map(\.name)

    // 이미 저장된 거래의 키 (예전 형식 키도 내용으로 다시 계산해서 함께 비교)
    let existing = (try? ctx.fetch(FetchDescriptor<LedgerEntry>())) ?? []
    var known = Set<String>()
    for e in existing {
        known.insert(e.dedupeKey)
        known.insert(contentKey(date: e.date, amount: e.originalAmount ?? e.amount, balance: e.balance))
    }
    let deleted = Set(((try? ctx.fetch(FetchDescriptor<DeletedKey>())) ?? []).map(\.key))
    let subs = (try? ctx.fetch(FetchDescriptor<Subscription>())) ?? []

    var seen = Set<String>()          // 겹쳐 찍은 스크린샷 사이의 중복 방지
    var result: [DraftBatch] = []

    for item in items {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let rows = try? await OCR.recognizeRows(from: image) else { continue }

        let txs = KBInboxParser().parse(rows: rows,
                                        fallbackDate: overrideAll ? nil : fixedDate,
                                        overrideDate: overrideAll ? fixedDate : nil)
        let bad = chainBreaks(txs)
        var entries: [DraftEntry] = []

        for (i, t) in txs.enumerated() {
            let cat = category(for: t.memo, rules: rules)
            var d = DraftEntry(isWithdrawal: t.kind == .withdrawal,
                               amount: t.amount, memo: t.memo, date: t.date,
                               account: t.accountLast4 ?? "", balance: t.balance,
                               category: cat,
                               categoryStatus: cat == nil ? "none" : "confirmed",
                               needsReview: bad.contains(i))
            d.fromRule = (cat != nil)
            d.dateGuessed = t.dateGuessed
            d.originalKey = dedupeKey(d)

            let key = d.originalKey
            d.isDuplicate = known.contains(key) || seen.contains(key) || deleted.contains(key)
            d.include = !d.isDuplicate
            seen.insert(key)

            // 정기구독으로 보이는 출금이면 구독 이름을 달고, 카테고리가 비어 있으면 구독의 카테고리를 추천
            if d.isWithdrawal, !d.isDuplicate,
               let sub = subs.first(where: { $0.matches(memo: d.memo, amount: d.amount, date: d.date) }) {
                d.subscriptionName = sub.name
                if d.category == nil, let c = sub.categoryName {
                    d.category = c
                    d.categoryStatus = "suggested"
                }
            }

            // 규칙에 없는 출금 건은 온디바이스 AI가 추천 (확정 아님)
            if d.category == nil, d.isWithdrawal, !d.isDuplicate {
                let hour = Calendar.current.component(.hour, from: d.date)
                if let c = await suggest(memo: d.memo, amount: d.amount, hour: hour, allowed: allowed) {
                    d.category = c
                    d.categoryStatus = "suggested"
                }
            }
            entries.append(d)
        }
        result.append(DraftBatch(image: image, entries: entries, rawRows: rows))
    }
    return result
}
