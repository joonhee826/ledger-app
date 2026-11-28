import SwiftUI
import SwiftData

struct CategoryPicker: View {
    let isWithdrawal: Bool
    @Binding var selection: String?
    @Query(sort: \CategoryItem.sortOrder) private var categories: [CategoryItem]
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var newName = ""

    private var visible: [CategoryItem] {
        categories.filter { $0.direction == .both || $0.direction == (isWithdrawal ? .out : .in) }
    }

    var body: some View {
        List {
            ForEach(visible) { c in
                Button {
                    selection = c.name
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: c.symbol)
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Color(hex: c.colorHex), in: RoundedRectangle(cornerRadius: 10))
                        Text(c.name).foregroundStyle(.primary)
                        Spacer()
                        if selection == c.name { Image(systemName: "checkmark") }
                    }
                }
            }
            Button { adding = true } label: {
                Label("새 카테고리 추가", systemImage: "plus")
            }
        }
        .navigationTitle("카테고리")
        .navigationBarTitleDisplayMode(.inline)
        .alert("새 카테고리", isPresented: $adding) {
            TextField("이름", text: $newName)
            Button("추가", action: addCategory)
            Button("취소", role: .cancel) { newName = "" }
        }
    }

    private func addCategory() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        newName = ""
        guard !name.isEmpty, !categories.contains(where: { $0.name == name }) else { return }
        ctx.insert(CategoryItem(name: name, kind: .expense, direction: .out, symbol: "tag",
                                colorHex: "6B7685",
                                sortOrder: (categories.map(\.sortOrder).max() ?? 0) + 1))
        try? ctx.save()
    }
}
