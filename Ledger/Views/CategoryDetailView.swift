import SwiftUI
import SwiftData

/// 통계에서 카테고리를 눌렀을 때: 그 달, 그 카테고리 거래만 모아 보고 수정/삭제
struct CategoryDetailView: View {
    let categoryName: String
    let month: Date
    let included: Set<String>

    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query private var categories: [CategoryItem]
    @Environment(\.modelContext) private var ctx
    @State private var editing: LedgerEntry?
    @State private var pendingDelete: LedgerEntry?

    /// 통계가 이 카테고리로 센 거래와 똑같은 기준
    private var items: [LedgerEntry] {
        spendingEntries(entries, categories: categories, month: month, included: included)
            .filter { ($0.category ?? "카테고리 없음") == categoryName }
    }

    private var total: Int { items.reduce(0) { $0 + $1.amount } }

    private func item(named name: String?) -> CategoryItem? {
        guard let name else { return nil }
        return categories.first { $0.name == name }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(month.formatted(.dateTime.year().month(.wide)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(total.formatted())원").font(.title.bold())
                    Text("\(items.count)건").font(.subheadline).foregroundStyle(.secondary)
                }
            }

            if items.isEmpty {
                Text("이 달에는 남은 거래가 없어").foregroundStyle(.secondary)
            }

            Section {
                ForEach(items) { e in
                    LedgerRow(entry: e, category: item(named: e.category))
                        .contentShape(Rectangle())
                        .onTapGesture { editing = e }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { pendingDelete = e } label: {
                                Label("삭제", systemImage: "trash")
                            }
                        }
                }
            } footer: {
                Text("거래를 누르면 수정하거나 금액을 조정할 수 있고, 왼쪽으로 밀면 삭제할 수 있어.")
            }
        }
        .navigationTitle(categoryName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { EditEntryView(entry: $0) }
        .confirmationDialog(
            "이 거래를 삭제할까?",
            isPresented: Binding(get: { pendingDelete != nil },
                                 set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                if let e = pendingDelete { deleteEntry(e, ctx: ctx) }
                pendingDelete = nil
            }
            Button("취소", role: .cancel) { pendingDelete = nil }
        }
    }
}
