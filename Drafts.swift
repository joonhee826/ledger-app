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
}

struct DraftBatch: Identifiable {
    let id = UUID()
    let image: UIImage
    var entries: [DraftEntry]
    let rawRows: [String]             // OCR 원문 (확인/디버깅용)
}

func dedupeKey(_ e: DraftEntry) -> String {
    "\(Int(e.date.timeIntervalSince1970))|\(e.amount)|\(e.memo)|\(e.balance)"
}

/// 스크린샷 → OCR → 파싱 → (중복 표시, 규칙/AI 분류). 여기서는 저장하지 않음.
@MainActor
func buildBatches(from items: [PhotosPickerItem], ctx: ModelContext) async -> [DraftBatch] {
    let rules = (try? ctx.fetch(FetchDescriptor<CategoryRule>())) ?? []
    let cats = (try? ctx.fetch(FetchDescriptor<CategoryItem>())) ?? []
    let allowed = cats
        .filter { $0.kind == .expense && $0.name != "카테고리 없음" }
        .sorted { $0.sortOrder < $1.sortOrder }
        .map(\.name)

    let deleted = Set(((try? ctx.fetch(FetchDescriptor<DeletedKey>())) ?? []).map(\.key))
    var seen = Set<String>()          // 겹쳐 찍은 스크린샷 사이의 중복 방지
    var result: [DraftBatch] = []

    for item in items {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let rows = try? await OCR.recognizeRows(from: image) else { continue }

        let txs = KBInboxParser().parse(rows: rows)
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
            d.originalKey = dedupeKey(d)

            let key = d.originalKey
            let inDB = (try? ctx.fetchCount(FetchDescriptor<LedgerEntry>(
                predicate: #Predicate { $0.dedupeKey == key }))) ?? 0
            d.isDuplicate = inDB > 0 || seen.contains(key) || deleted.contains(key)
            d.include = !d.isDuplicate
            seen.insert(key)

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
