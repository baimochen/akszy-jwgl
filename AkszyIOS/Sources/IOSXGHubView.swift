import SwiftUI

/// iOS 移动学工综合视图（分段切换首页 / 应用 / 通讯录，全部采用 Apple HIG 与 SF Symbols）
struct IOSXGHubView: View {
    enum Segment: String, CaseIterable, Identifiable {
        case home = "首页"
        case affairs = "应用"
        case contacts = "通讯录"
        var id: String { rawValue }
    }

    struct XGNavTarget: Hashable {
        let title: String
        let module: XGNativeModule
    }

    @ObservedObject var store: XGStore
    @State private var segment: Segment = .home
    @State private var selectedTarget: XGNavTarget?

    init(store: XGStore, initialSegment: Segment = .home) {
        self.store = store
        _segment = State(initialValue: initialSegment)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("学工板块", selection: $segment) {
                ForEach(Segment.allCases) { seg in
                    Text(seg.rawValue).tag(seg)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            switch segment {
            case .home:
                XGHomeView(store: store) { title, mod in
                    selectedTarget = XGNavTarget(title: title, module: mod)
                }
            case .affairs:
                XGAffairsView(store: store) { title, mod in
                    selectedTarget = XGNavTarget(title: title, module: mod)
                }
            case .contacts:
                XGContactsView(store: store)
            }
        }
        .navigationTitle("移动学工")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedTarget) { target in
            XGModuleDetailView(title: target.title, module: target.module, store: store)
        }
    }
}
