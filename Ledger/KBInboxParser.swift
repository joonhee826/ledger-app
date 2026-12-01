import Foundation

enum TxKind { case withdrawal, deposit }

struct InboxTx {
    let kind: TxKind
    let amount: Int
    let memo: String
    let balance: Int
    let date: Date
    let accountLast4: String?
    let dateGuessed: Bool          // 날짜 줄을 못 읽어서 추정한 날짜인지
}

/// 국민은행 앱 알림함 화면(OCR로 줄 단위로 묶인 텍스트)을 거래로 바꿈.
/// 화면 형식: [날짜 헤더] → "출금 N원 시:분" → 적요 → 계좌(마스킹) → "잔액 N원"
struct KBInboxParser {
    // 확장 구분자(#/ /#)를 써서 Swift 5 모드에서도 정규식 리터럴이 동작함
    private let dateHeader = #/(?<m>\d{1,2})\.(?<d>\d{1,2})\s*[월화수목금토일]/#
    // 줄 맨 앞에 아이콘이 "₩", "®" 같은 글자로 읽혀 붙으므로 ^ 없이 줄 어디서든 찾음
    private let anchor     = #/(?<kind>출금|입금)\s*(?<amount>[\d,]+)원\s*(?<time>\d{1,2}:\d{2})?/#
    private let timeOnly   = #/^(?<h>\d{1,2}):(?<mi>\d{2})$/#
    private let account    = #/\*+(?<last>\d{3,4})/#
    private let balance    = #/잔액\s*(?<b>[\d,]+)/#

    private struct Pending {
        var kind: TxKind
        var amount: Int
        var hour: Int?
        var minute: Int?
        var memo: String?
        var last4: String?
    }

    /// fallbackDate: 날짜 줄이 나오기 전의 거래에 쓸 날짜 (사용자가 직접 지정)
    /// overrideDate: 스크린샷의 날짜 줄과 상관없이 모든 거래에 쓸 날짜
    func parse(rows: [String], captureDate: Date = .now,
               fallbackDate: Date? = nil, overrideDate: Date? = nil) -> [InboxTx] {
        let cal = Calendar.current
        var day = overrideDate ?? fallbackDate ?? captureDate
        var knownDay = (overrideDate != nil) || (fallbackDate != nil)
        var cur: Pending?
        var out: [InboxTx] = []

        for row in rows {
            // 날짜 헤더: 연도는 캡처 시점 기준, 미래가 되면 작년으로
            if let h = row.firstMatch(of: dateHeader), let m = Int(h.m), let d = Int(h.d) {
                if overrideDate == nil {
                    var c = cal.dateComponents([.year], from: captureDate)
                    c.month = m
                    c.day = d
                    var dt = cal.date(from: c) ?? captureDate
                    if dt > captureDate { dt = cal.date(byAdding: .year, value: -1, to: dt) ?? dt }
                    day = dt
                    knownDay = true
                }
                cur = nil
                continue
            }

            // 거래 시작 줄
            if let a = row.firstMatch(of: anchor) {
                var p = Pending(kind: a.kind == "입금" ? .deposit : .withdrawal,
                                amount: Int(a.amount.replacingOccurrences(of: ",", with: "")) ?? 0)
                if let t = a.time?.split(separator: ":"), t.count == 2 {
                    p.hour = Int(t[0])
                    p.minute = Int(t[1])
                }
                cur = p
                continue
            }

            guard var p = cur else { continue }     // 거래 밖의 줄(포인트 알림 등)은 무시

            if let t = row.firstMatch(of: timeOnly) {              // 시간이 따로 읽힌 경우
                p.hour = Int(t.h)
                p.minute = Int(t.mi)
                cur = p
            } else if let b = row.firstMatch(of: balance) {        // 잔액이 나오면 한 건 완성
                let when = cal.date(bySettingHour: p.hour ?? 0, minute: p.minute ?? 0,
                                    second: 0, of: day) ?? day
                out.append(InboxTx(kind: p.kind, amount: p.amount, memo: p.memo ?? "",
                                   balance: Int(b.b.replacingOccurrences(of: ",", with: "")) ?? 0,
                                   date: when, accountLast4: p.last4,
                                   dateGuessed: !knownDay))
                cur = nil
            } else if let a = row.firstMatch(of: account) {
                p.last4 = String(a.last)
                cur = p
            } else if p.memo == nil {
                p.memo = row                                        // 첫 일반 텍스트 = 적요
                cur = p
            }
        }
        return out
    }
}

/// 화면 순서(최신 → 과거)로 이어지는 두 건의 잔액이 안 맞는 항목의 인덱스.
/// 과거 건의 잔액 = 최신 건의 잔액 + (출금이면 +금액, 입금이면 −금액)
func chainBreaks(_ txs: [InboxTx]) -> Set<Int> {
    var bad = Set<Int>()
    guard txs.count > 1 else { return bad }
    for i in 0..<(txs.count - 1) {
        let newer = txs[i], older = txs[i + 1]
        guard newer.accountLast4 == older.accountLast4 else { continue }
        let expected = newer.balance + (newer.kind == .withdrawal ? newer.amount : -newer.amount)
        if expected != older.balance {
            bad.insert(i)
            bad.insert(i + 1)
        }
    }
    return bad
}
