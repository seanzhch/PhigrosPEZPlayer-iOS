import SwiftUI

struct TVButton<Content: View>: View {
    @Environment(\.isFocused) private var focused
    let action: () -> Void
    let baseFill: Color
    let accent: Color
    let corner: CGFloat
    let label: () -> Content

    init(action: @escaping () -> Void,
         baseFill: Color = Color.white.opacity(0.08),
         accent: Color = .white,
         corner: CGFloat = 18,
         @ViewBuilder label: @escaping () -> Content) {
        self.action = action
        self.baseFill = baseFill
        self.accent = accent
        self.corner = corner
        self.label = label
    }

    var body: some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: corner)
                        .fill(focused ? accent.opacity(0.30) : baseFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: corner)
                        .stroke(focused ? accent : Color.white.opacity(0.14),
                                lineWidth: focused ? 3 : 1)
                        .padding(focused ? 2 : 0)
                )
                .contentShape(RoundedRectangle(cornerRadius: corner))
        }
        .buttonStyle(.plain)
    }
}
