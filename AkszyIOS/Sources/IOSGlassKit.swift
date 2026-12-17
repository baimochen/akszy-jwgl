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

/// 极光流体动态背景（Aurora Fluid Backdrop，仅 iOS 启动与登录页使用）
struct IOSAuroraBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @State private var animate = false

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 320)
            let h = max(geo.size.height, 480)
            let isDark = scheme == .dark

            ZStack {
                LinearGradient(
                    colors: isDark
                        ? [Color(red: 0.059, green: 0.090, blue: 0.165),
                           Color(red: 0.118, green: 0.106, blue: 0.294),
                           Color(red: 0.035, green: 0.051, blue: 0.102)]
                        : [Color(red: 0.878, green: 0.949, blue: 0.996),
                           Color(red: 0.780, green: 0.824, blue: 0.996),
                           Color(red: 0.961, green: 0.816, blue: 0.996)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // 左上冷蓝流体光晕
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.22, green: 0.74, blue: 0.97).opacity(isDark ? 0.55 : 0.75),
                                     Color(red: 0.15, green: 0.39, blue: 0.92).opacity(0)],
                            center: .center, startRadius: 8, endRadius: w * 0.48
                        )
                    )
                    .frame(width: w * 0.95, height: w * 0.95)
                    .blur(radius: 44)
                    .offset(
                        x: animate ? -w * 0.18 : -w * 0.32,
                        y: animate ? -h * 0.18 : -h * 0.30
                    )

                // 右侧品紫流体光晕
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.96, green: 0.45, blue: 0.71).opacity(isDark ? 0.48 : 0.68),
                                     Color(red: 0.58, green: 0.20, blue: 0.92).opacity(0)],
                            center: .center, startRadius: 8, endRadius: w * 0.50
                        )
                    )
                    .frame(width: w * 0.98, height: w * 0.98)
                    .blur(radius: 46)
                    .offset(
                        x: animate ? w * 0.26 : w * 0.38,
                        y: animate ? -h * 0.04 : -h * 0.14
                    )

                // 左下青绿流体光晕
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.20, green: 0.83, blue: 0.60).opacity(isDark ? 0.42 : 0.62),
                                     Color(red: 0.02, green: 0.71, blue: 0.83).opacity(0)],
                            center: .center, startRadius: 8, endRadius: w * 0.45
                        )
                    )
                    .frame(width: w * 0.88, height: w * 0.88)
                    .blur(radius: 42)
                    .offset(
                        x: animate ? -w * 0.14 : -w * 0.28,
                        y: animate ? h * 0.24 : h * 0.14
                    )

                // 右下暖阳流体光晕
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.98, green: 0.75, blue: 0.14).opacity(isDark ? 0.36 : 0.58),
                                     Color(red: 0.98, green: 0.44, blue: 0.52).opacity(0)],
                            center: .center, startRadius: 8, endRadius: w * 0.42
                        )
                    )
                    .frame(width: w * 0.82, height: w * 0.82)
                    .blur(radius: 40)
                    .offset(
                        x: animate ? w * 0.18 : w * 0.30,
                        y: animate ? h * 0.30 : h * 0.22
                    )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
    }
}

/// 三层 Liquid Glass 校徽图标（底座液态玻璃 + 中央高清校徽 + 顶层高光反射帽）
struct IOSSchoolCrestIcon: View {
    var size: CGFloat = 82

    var body: some View {
        let outerR = size * 0.28
        let innerSize = size * 0.83
        let innerR = size * 0.22

        ZStack {
            // 1. 底座液态玻璃层
            RoundedRectangle(cornerRadius: outerR, style: .continuous)
                .fill(Color.white.opacity(0.24))
                .frame(width: size, height: size)
                .liquidGlassSurface(
                    in: RoundedRectangle(cornerRadius: outerR, style: .continuous),
                    interactive: false
                )
                .shadow(color: .black.opacity(0.22), radius: 14, x: 0, y: 10)

            // 2. 中央真实阿克苏校徽核心
            ZStack {
                RoundedRectangle(cornerRadius: innerR, style: .continuous)
                    .fill(Color.white)
                Image("SchoolCrest")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(size * 0.03)
            }
            .frame(width: innerSize, height: innerSize)
            .clipShape(RoundedRectangle(cornerRadius: innerR, style: .continuous))
            .shadow(color: Color(red: 0.62, green: 0.11, blue: 0.16).opacity(0.24), radius: 8, x: 0, y: 4)

            // 3. 顶层斜向液态玻璃高光反射帽
            RoundedRectangle(cornerRadius: outerR, style: .continuous)
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.46), location: 0.0),
                            .init(color: .white.opacity(0.08), location: 0.36),
                            .init(color: .clear, location: 0.58),
                            .init(color: .white.opacity(0.16), location: 1.0),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: outerR, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.58), lineWidth: 0.8)
                )
                .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
    }
}
