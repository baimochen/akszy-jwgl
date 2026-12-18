import SwiftUI

/// iOS 办公 OA 综合视图（分段切换工作台 / 消息，通讯录已移入 OA 消息页）
struct IOSOAHubView: View {
    enum Segment: String, CaseIterable, Identifiable {
        case workbench = "工作台"
        case messages = "消息"
        var id: String { rawValue }
    }

    @ObservedObject var store: OAStore
    @State private var segment: Segment = .workbench
    @State private var selectedItem: OAWorkbenchItem?

    init(store: OAStore, initialSegment: Segment = .workbench) {
        self.store = store
        _segment = State(initialValue: initialSegment)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("办公板块", selection: $segment) {
                ForEach(Segment.allCases) { seg in
                    Text(seg.rawValue).tag(seg)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            switch segment {
            case .workbench:
                OAWorkbenchView(store: store) { item in
                    selectedItem = item
                }
            case .messages:
                OAMessagesView(store: store) {
                    if let todo = OAWorkbenchItem.allItems.first(where: { $0.id == "doing" }) {
                        selectedItem = todo
                    }
                }
            }
        }
        .navigationTitle("办公 OA")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedItem) { item in
            OAModuleDetailView(title: item.title, route: item.route, store: store)
        }
    }
}
