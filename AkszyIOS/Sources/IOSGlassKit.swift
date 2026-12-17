import SwiftUI

/// iOS 26 原生液态玻璃（Liquid Glass）与 iOS 17-18 Material 兼容工具集
/// 遵循 Apple HIG：
/// - 浮层控件、导航芯片、操作胶囊与底部标签栏使用 Liquid Glass（`.glassEffect` / `.buttonStyle(.glass*)`）
/// - 正文滚动物料保持原生 `.insetGrouped` 列表 / 卡片，避免“玻璃叠玻璃”视觉干扰

extension View {
    @ViewBuilder
    func liquidGlassSurface<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            let base = tint.map { Glass.regular.tint($0) } ?? Glass.regular
            let styled = interactive ? base.interactive() : base
            self.glassEffect(styled, in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.08), lineWidth: 0.6))
        }
    }

    @ViewBuilder
    func liquidGlassCard(cornerRadius: CGFloat = 20, tint: Color? = nil, interactive: Bool = false) -> some View {
        self.liquidGlassSurface(
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
            tint: tint,
            interactive: interactive
        )
    }

    @ViewBuilder
    func liquidGlassPill(tint: Color? = nil, interactive: Bool = true) -> some View {
        self.liquidGlassSurface(in: Capsule(), tint: tint, interactive: interactive)
    }

    @ViewBuilder
    func liquidGlassProminentButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func liquidGlassButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    func iosMinimizeTabBarOnScroll() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }

    @ViewBuilder
    func liquidGlassID<ID: Hashable & Sendable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffectID(id, in: namespace)
        } else {
            self
        }
    }
}

struct LiquidGlassContainer<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}
