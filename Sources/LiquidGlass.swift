import SwiftUI

/// Liquid Glass: на iOS 26 (если собрано Xcode 26) — настоящий системный эффект,
/// иначе — имитация: материал + блик + светящаяся кромка.
struct LiquidGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color?
    var interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(realGlass(), in: shape)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func realGlass() -> Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
    #endif

    private func fallback(_ content: Content) -> some View {
        content
            .background(
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(
                        LinearGradient(colors: [Color.white.opacity(0.30), Color.white.opacity(0.03)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    if let tint { shape.fill(tint) }
                }
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.75), Color.white.opacity(0.06), Color.white.opacity(0.4)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.18), radius: 14, y: 6)
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: shape, tint: tint, interactive: interactive))
    }
}
