import SwiftUI
import SwiftData

/// 금액 조정에 쓰는 사칙연산
enum AdjustOp: String, CaseIterable, Identifiable {
    case add = "+", sub = "−", mul = "×", div = "÷"
    var id: String { rawValue }

    func apply(_ a: Double, _ b: Double) -> Double? {
        switch self {
        case .add: return a + b
        case .sub: return a - b
        case .mul: return a * b
        case .div: return b == 0 ? nil : a / b
        }
    }
}

struct EditEntryView: View {
    @Bindable var entry: LedgerEntry
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var remember = false
    @State private var op: AdjustOp = .div
    @State private var operandText = ""
    @State private var people = 2
    @State private var errorText: String?

    private var parsedOperand: Double? {
        Double(operandText.replacingOccurrences(of: ",", with: ""))
    }

    /// 입력한 연산을 적용하면 나올 금액 (미리보기)
    private var preview: Int? {
        guard let b = parsedOperand,
              let r = op.apply(Double(entry.amount), b),
              r.isFinite, r >= 0, r < 1e12 else { return nil }
        return Int(r.rounded())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(entry.isWithdrawal ? "출금" : "입금").foregroundStyle(.secondary)
                        TextField("금액", value: $entry.amount, format: .number)
                            .keyboardType(.numberPad)
                        Text("원")
                    }
                    DatePicker("일시", selection: $entry.date)
                    TextField("적요", text: $entry.memo)
                }

                Section {
                    if let o = entry.originalAmount {
                        HStack {
                            Text("원래 금액").foregroundStyle(.secondary)
                            Spacer()
                            Text("\(o.formatted())원")
                        }
                        if let n = entry.adjustNote {
                            HStack {
                                Text("조정 내역").foregroundStyle(.secondary)
                                Spacer()
                                Text(n)
                            }
                        }
                    }

                    Picker("연산", selection: $op) {
                        ForEach(AdjustOp.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        TextField("숫자 입력", text: $operandText)
                            .keyboardType(.decimalPad)
                        if let p = preview {
                            Text("→ \(p.formatted())원").foregroundStyle(.secondary)
                        }
                    }
                    Button("적용") { apply(op: op, operand: parsedOperand) }
                        .disabled(parsedOperand == nil)

                    Stepper("\(people)명이서 나눠 내기", value: $people, in: 2...30)
                    Button("÷\(people) 해서 내 몫만 남기기") {
                        apply(op: .div, operand: Double(people))
                    }

                    if entry.originalAmount != nil {
                        Button("원래 금액으로 되돌리기", role: .destructive) { resetAmount() }
                    }
                    if let e = errorText {
                        Text(e).font(.caption).foregroundStyle(.orange)
                    }
                } header: {
                    Text("금액 조정 (더치페이·정산)")
                } footer: {
                    Text("대표로 결제했을 때 내 몫만 남기는 용도야. 원 단위로 반올림해서, 3으로 나누면 1원쯤 차이날 수 있어.")
                }

                Section("카테고리") {
                    NavigationLink {
                        CategoryPicker(isWithdrawal: entry.isWithdrawal, selection: $entry.category)
                    } label: {
                        Text(entry.category ?? "선택")
                    }
                    Toggle("이 적요는 앞으로도 이 카테고리", isOn: $remember)
                        .disabled(entry.category == nil || entry.memo.isEmpty)
                }
            }
            .navigationTitle("거래 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("완료", action: finish) }
        }
    }

    private func apply(op: AdjustOp, operand: Double?) {
        errorText = nil
        guard let b = operand else { return }
        guard let r = op.apply(Double(entry.amount), b), r.isFinite, abs(r) < 1e12 else {
            errorText = "계산할 수 없어 (0으로 나누기 같은 경우)"
            return
        }
        guard r >= 0 else {
            errorText = "금액이 0원보다 작아질 수는 없어"
            return
        }
        if entry.originalAmount == nil { entry.originalAmount = entry.amount }
        entry.amount = Int(r.rounded())
        let step = "\(op.rawValue)\(b.formatted())"
        entry.adjustNote = [entry.adjustNote, step].compactMap { $0 }.joined(separator: " ")
        operandText = ""
    }

    private func resetAmount() {
        if let o = entry.originalAmount { entry.amount = o }
        entry.originalAmount = nil
        entry.adjustNote = nil
        errorText = nil
    }

    private func finish() {
        if let cat = entry.category {
            entry.categoryStatus = "confirmed"
            if remember, !entry.memo.isEmpty {
                upsertRule(keyword: entry.memo, category: cat, ctx: ctx)
                applyRuleToExisting(keyword: entry.memo, category: cat,
                                    isWithdrawal: entry.isWithdrawal, ctx: ctx)
            }
        }
        try? ctx.save()
        dismiss()
    }
}
