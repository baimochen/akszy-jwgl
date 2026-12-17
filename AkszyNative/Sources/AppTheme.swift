import SwiftUI

/// 全局字号缩放（设置面板可调）
enum AppFont {
    static var scale: CGFloat = 1.0
    static func f(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size * scale, weight: weight)
    }
}

enum Palette {
    static let sub = Color.secondary
    static let text = Color.primary

    static func bg(index: Int, dark: Bool) -> Color {
        let palette: [Color] = [
            Color(red: 0.35, green: 0.55, blue: 0.95),   // 蓝
            Color(red: 0.30, green: 0.72, blue: 0.50),   // 绿
            Color(red: 0.92, green: 0.45, blue: 0.45),   // 红
            Color(red: 0.95, green: 0.68, blue: 0.25),   // 橙
            Color(red: 0.62, green: 0.50, blue: 0.92),   // 紫
            Color(red: 0.25, green: 0.70, blue: 0.78),   // 青
            Color(red: 0.85, green: 0.45, blue: 0.68),   // 粉
            Color(red: 0.55, green: 0.62, blue: 0.30),   // 橄榄
        ]
        let c = palette[abs(index) % palette.count]
        return dark ? c.opacity(0.32) : c.opacity(0.18)
    }

    /// FNV-1a：比"字符码相加"均匀得多，同类课一定同色、不同课基本不撞
    static func fnv(_ s: String) -> UInt32 {
        var h: UInt32 = 2166136261
        for b in s.utf8 {
            h ^= UInt32(b)
            h = h &* 16777619
        }
        return h
    }
}

struct LoginBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 320)
            let h = max(geo.size.height, 480)
            ZStack {
                if scheme == .dark {
                    LinearGradient(
                        colors: [Color(red: 0.08, green: 0.11, blue: 0.18),
                                 Color(red: 0.12, green: 0.09, blue: 0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Circle().fill(Color.blue.opacity(0.28)).frame(width: w * 1.1).blur(radius: 90)
                        .offset(x: -w * 0.32, y: -h * 0.22)
                    Circle().fill(Color.purple.opacity(0.24)).frame(width: w * 0.95).blur(radius: 90)
                        .offset(x: w * 0.35, y: h * 0.24)
                    Circle().fill(Color.teal.opacity(0.20)).frame(width: w * 0.80).blur(radius: 80)
                        .offset(x: w * 0.20, y: -h * 0.26)
                } else {
                    LinearGradient(
                        colors: [Color(red: 0.87, green: 0.91, blue: 0.97),
                                 Color(red: 0.97, green: 0.94, blue: 0.94)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Circle().fill(Color.blue.opacity(0.22)).frame(width: w * 1.1).blur(radius: 90)
                        .offset(x: -w * 0.35, y: -h * 0.22)
                    Circle().fill(Color.pink.opacity(0.18)).frame(width: w * 0.95).blur(radius: 90)
                        .offset(x: w * 0.38, y: h * 0.24)
                    Circle().fill(Color.teal.opacity(0.14)).frame(width: w * 0.80).blur(radius: 80)
                        .offset(x: w * 0.22, y: -h * 0.26)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }
}
