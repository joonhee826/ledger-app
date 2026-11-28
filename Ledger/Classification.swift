import Foundation
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - 규칙 기반 분류

/// 적요에 키워드가 포함되면 매칭. 여러 개면 더 긴(구체적인) 키워드가 우선.
func category(for memo: String, rules: [CategoryRule]) -> String? {
    rules.filter { !$0.keyword.isEmpty && memo.contains($0.keyword) }
         .max { $0.keyword.count < $1.keyword.count }?
         .category
}

func upsertRule(keyword: String, category: String, ctx: ModelContext) {
    let existing = (try? ctx.fetch(FetchDescriptor<CategoryRule>(
        predicate: #Predicate { $0.keyword == keyword }))) ?? []
    if let r = existing.first {
        r.category = category
    } else {
        ctx.insert(CategoryRule(keyword: keyword, category: category))
    }
}

/// 같은 적요의 미확정 거래(미분류, AI 추천)를 한 번에 확정
func applyRuleToExisting(keyword: String, category: String, isWithdrawal: Bool, ctx: ModelContext) {
    let candidates = (try? ctx.fetch(FetchDescriptor<LedgerEntry>(
        predicate: #Predicate { $0.categoryStatus != "confirmed" }))) ?? []
    for e in candidates where e.isWithdrawal == isWithdrawal && e.memo.contains(keyword) {
        e.category = category
        e.categoryStatus = "confirmed"
    }
}

// MARK: - 온디바이스 AI 추천 (Apple Foundation Models, iOS 26+)

/// 지원 기기/OS가 아니거나 모르겠으면 nil. 허용 목록 밖의 답도 nil.
func suggest(memo: String, amount: Int, hour: Int, allowed: [String]) async -> String? {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
        return await suggestOnDevice(memo: memo, amount: amount, hour: hour, allowed: allowed)
    }
    #endif
    return nil
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct CategorySuggestion {
    @Guide(description: "허용 목록 중 하나의 이름을 그대로. 근거가 부족하면 '모름'")
    var category: String
}

@available(iOS 26.0, *)
private func suggestOnDevice(memo: String, amount: Int, hour: Int, allowed: [String]) async -> String? {
    guard case .available = SystemLanguageModel.default.availability else { return nil }

    let session = LanguageModelSession(instructions: """
        너는 가계부 분류기야. 은행 출금 적요를 보고 카테고리 하나를 고른다.
        반드시 허용 목록에 있는 이름만 그대로 답한다.
        가맹점이 불분명하거나 결제 중개 서비스 이름뿐이면 '모름'이라고 답한다.
        사람 이름처럼 보이는 적요는 '모름'이라고 답한다.
        추측으로 단정하지 않는다.
        """)

    let prompt = """
        적요: \(memo)
        금액: \(amount)원
        시간대: \(hour)시
        허용 목록: \(allowed.joined(separator: ", "))
        """
    guard let r = try? await session.respond(to: prompt, generating: CategorySuggestion.self)
    else { return nil }
    let c = r.content.category
    return allowed.contains(c) ? c : nil
}
#endif
