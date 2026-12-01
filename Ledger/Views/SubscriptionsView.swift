import SwiftUI
import SwiftData

/// 정기구독 목록: 월 환산 합계, 다음 결제일, 이번 달 결제 확인 여부
struct SubscriptionsView: View {
    @Query(sort: \Subscription.name) private var subs: [Subscription]
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query private var categories: [CategoryItem]

    @State private var editing: Subscription?
    @State private var adding = false

    private var active: [Subscription] { subs.filter { $0.isActive } }

    private var monthlyTotal: Int {
        Int((Double(active.reduce(0) { $0 + $1.annualAmount }) / 12).rounded())
    }
    private var annualTotal: Int { active.reduce(0) { $0 + $1.annualAmount } }

    private var sorted: [Subscription] {
        subs.sorted {
            if $0.isActive != $1.isActive { return $0.isActive }
            return ($0.nextDue ?? .distantFuture) < ($1.nextDue ?? .distantFuture)
        }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("한 달에 나가는 구독료").font(.subheadline).foregroundStyle(.secondary)
                    Text("\(monthlyTotal.formatted())원")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("1년이면 \(annualTotal.formatted())원 · 사용 중 \(active.count)개")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            if subs.isEmpty {
                Section {
                    Text("아직 등록한 구독이 없어. 오른쪽 위 + 버튼으로 추가해봐.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(sorted) { s in
                    row(s)
                        .contentShape(Rectangle())
                        .onTapGesture { editing = s }
                }
            } footer: {
                if !subs.isEmpty {
                    Text("가져온 거래가 결제일 ±3일 안에 같은 금액이거나 적요 키워드가 맞으면, 검토 화면에서 구독으로 알아봐줘.")
                }
            }
        }
        .navigationTitle("정기구독")
        .toolbar {
            Button { adding = true } label: { Image(systemName: "plus") }
        }
        .sheet(item: $editing) { SubscriptionEditView(sub: $0) }
        .sheet(isPresented: $adding) { SubscriptionEditView(sub: nil) }
    }

    private func row(_ s: Subscription) -> some View {
        let cat = categories.first { $0.name == s.categoryName }
        return HStack(spacing: 12) {
            CategoryBadge(symbol: cat?.symbol ?? "arrow.triangle.2.circlepath",
                          colorHex: cat?.colorHex ?? "6B7685")
                .opacity(s.isActive ? 1 : 0.4)
            VStack(alignment: .leading, spacing: 3) {
                Text(s.name)
                Text(subtitle(s)).font(.caption).foregroundStyle(.secondary)
                if s.isActive, paidThisPeriod(s) {
                    Label("이번 결제 확인됨", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.income)
                }
            }
            Spacer(minLength: 8)
            Text("\(s.amount.formatted())원").moneyStyle()
        }
        .opacity(s.isActive ? 1 : 0.5)
    }

    private func subtitle(_ s: Subscription) -> String {
        guard s.isActive else { return "사용 안 함" }
        let cycle = s.cycle == .monthly ? "매월 \(s.day)일" : "매년 \(s.month)월 \(s.day)일"
        guard let due = s.nextDue else { return cycle }
        let days = Calendar.current.dateComponents([.day],
                       from: Calendar.current.startOfDay(for: Date()), to: due).day ?? 0
        let dday = days == 0 ? "오늘" : "D-\(days)"
        return "\(cycle) · 다음 결제 \(due.formatted(.dateTime.month().day())) (\(dday))"
    }

    /// 이 구독으로 인식된 거래가 이번 달(매년이면 올해)에 저장돼 있는지
    private func paidThisPeriod(_ s: Subscription) -> Bool {
        let cal = Calendar.current
        let unit: Calendar.Component = (s.cycle == .monthly) ? .month : .year
        return entries.contains {
            $0.subscriptionName == s.name && cal.isDate($0.date, equalTo: Date(), toGranularity: unit)
        }
    }
}

// MARK: - 추가/수정

struct SubscriptionEditView: View {
    let sub: Subscription?          // nil이면 새로 추가

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var amountText: String
    @State private var cycle: SubCycle
    @State private var day: Int
    @State private var month: Int
    @State private var categoryName: String?
    @State private var keyword: String
    @State private var isActive: Bool
    @State private var notify: Bool
    @State private var confirmDelete = false

    init(sub: Subscription?) {
        self.sub = sub
        _name = State(initialValue: sub?.name ?? "")
        _amountText = State(initialValue: sub.map { String($0.amount) } ?? "")
        _cycle = State(initialValue: sub?.cycle ?? .monthly)
        _day = State(initialValue: sub?.day ?? Calendar.current.component(.day, from: Date()))
        _month = State(initialValue: sub?.month ?? Calendar.current.component(.month, from: Date()))
        _categoryName = State(initialValue: sub?.categoryName)
        _keyword = State(initialValue: sub?.keyword ?? "")
        _isActive = State(initialValue: sub?.isActive ?? true)
        _notify = State(initialValue: sub?.notifyBefore ?? true)
    }

    private var amount: Int? {
        Int(amountText.replacingOccurrences(of: ",", with: ""))
    }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (amount ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("이름 (예: 넷플릭스)", text: $name)
                    HStack {
                        TextField("금액", text: $amountText).keyboardType(.numberPad)
                        Text("원")
                    }
                }

                Section {
                    Picker("주기", selection: $cycle) {
                        ForEach(SubCycle.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if cycle == .yearly {
                        Picker("결제 월", selection: $month) {
                            ForEach(1...12, id: \.self) { Text("\($0)월").tag($0) }
                        }
                    }
                    Picker("결제일", selection: $day) {
                        ForEach(1...31, id: \.self) { Text("\($0)일").tag($0) }
                    }
                } footer: {
                    Text("그 달에 해당 날짜가 없으면(예: 31일) 말일로 계산해.")
                }

                Section("카테고리") {
                    NavigationLink {
                        CategoryPicker(isWithdrawal: true, selection: $categoryName)
                    } label: {
                        Text(categoryName ?? "선택 안 함")
                    }
                }

                Section {
                    TextField("적요 키워드 (선택)", text: $keyword)
                } header: {
                    Text("자동 인식")
                } footer: {
                    Text("스크린샷 적요에 이 글자가 들어 있으면 이 구독으로 인식해. 비워두면 같은 금액이 결제 예정일 ±3일 안에 나올 때 인식해.")
                }

                Section {
                    Toggle("결제 하루 전에 알림", isOn: $notify)
                    Toggle("사용 중", isOn: $isActive)
                }

                if sub != nil {
                    Section {
                        Button("이 구독 삭제", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(sub == nil ? "구독 추가" : "구독 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save).disabled(!canSave)
                }
            }
            .confirmationDialog("이 구독을 삭제할까?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("삭제", role: .destructive) {
                    if let s = sub { ctx.delete(s); try? ctx.save() }
                    dismiss()
                }
                Button("취소", role: .cancel) {}
            }
        }
    }

    private func save() {
        guard let amount, canSave else { return }
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        let cleanKeyword = keyword.trimmingCharacters(in: .whitespaces)

        if let s = sub {
            s.name = cleanName
            s.amount = amount
            s.cycleRaw = cycle.rawValue
            s.day = day
            s.month = month
            s.categoryName = categoryName
            s.keyword = cleanKeyword
            s.isActive = isActive
            s.notifyBefore = notify
        } else {
            ctx.insert(Subscription(name: cleanName, amount: amount, cycle: cycle,
                                    day: day, month: month, categoryName: categoryName,
                                    keyword: cleanKeyword, isActive: isActive,
                                    notifyBefore: notify))
        }
        try? ctx.save()
        dismiss()
    }
}
