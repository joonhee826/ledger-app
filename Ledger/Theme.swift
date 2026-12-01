import SwiftUI

enum Theme {
    static let accent = Color(hex: "4F6BED")
    static let income = Color(hex: "12B886")
    static let danger = Color(hex: "F0556A")
    static let radius: CGFloat = 20
}

extension View {
    /// 둥근 카드 배경
    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }

    /// 금액 숫자 스타일 (둥근 글꼴, 자릿수 정렬)
    func moneyStyle() -> some View {
        self
            .font(.system(.body, design: .rounded).weight(.semibold))
            .monospacedDigit()
    }
}

/// 카테고리 아이콘 (색 동그라미 + 심볼)
struct CategoryBadge: View {
    let symbol: String
    let colorHex: String
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hex: colorHex).gradient, in: Circle())
    }
}
