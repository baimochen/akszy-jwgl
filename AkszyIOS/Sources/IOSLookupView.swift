import SwiftUI

/// iOS 全校查课表（原生 .searchable + 实时联想候选列表 + 日/周双视图 + 导出）
struct IOSLookupView: View {
    var initialKind: LookupKind = .teacher
    var embedded: Bool = false
    var initialName: String = ""
    var autoQuery: Bool = false
    var onDismiss: (() -> Void)? = nil

    struct Suggestion: Identifiable {
        let id = UUID()
        let label: String
        let value: String
    }

    @State private var kind: LookupKind = .teacher
    @State private var keyword = ""
    @State private var suggestions: [Suggestion] = []
    @State private var selectedLabel = ""
    @State private var selectedValue = ""
    @State private var displayMode: IOSScheduleDisplayMode = .day
    @State private var selectedDay: Int = {
        let w = Calendar.current.component(.weekday, from: Date())
        return w == 1 ? 7 : w - 1
    }()

    @State private var semesters: [(String, String)] = []
    @State private var xnxqh = ""
    @State private var week = 0
    @State private var week1: Date?
    @State private var table = KBTable()

    @State private var busy = false
    @State private var error: String?
    @State private var toast: String?
    @State private var suggestTask: Task<Void, Never>?

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content
            }
        }
    }

    private var content: some View {
        VStack(spacing: 10) {
            filterHeader

            if !suggestions.isEmpty {
                suggestionList
            } else if busy && table.courses.isEmpty {
                ProgressView("正在查询课表…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let err = error, table.courses.isEmpty {
                ContentUnavailableView("查询失败", systemImage: "exclamationmark.triangle", description: Text(err))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if table.courses.isEmpty {
                ContentUnavailableView(
                    "输入\(kind.rawValue)名称搜索",
                    systemImage: "magnifyingglass",
                    description: Text(selectedLabel.isEmpty ? "支持实时联想选定后查询整学期或单周课表" : "未查询到 \(selectedLabel) 的课程安排")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if displayMode == .day {
                IOSDayScheduleList(
                    table: table,
                    week: week,
                    currentWeek: nil,
                    week1: week1,
                    selectedDay: $selectedDay
                )
            } else {
                ScheduleGrid(
                    days: table.days,
                    periods: table.periods,
                    courses: table.courses,
                    week: week,
                    week1: week1
                )
            }
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("全校查课表")
        .navigationBarTitleDisplayMode(embedded ? .inline : .large)
        .searchable(text: $keyword, prompt: "搜索\(kind.rawValue)姓名 / 编号…")
        .onSubmit(of: .search) {
            Task { await runDirectSearchOrPickFirst() }
        }
        .onChange(of: keyword) { _, newValue in
            scheduleSuggest(for: newValue)
        }
        .onChange(of: kind) { _, _ in
            suggestions = []
            error = nil
            scheduleSuggest(for: keyword)
        }
        .onChange(of: initialKind) { _, newKind in
            kind = newKind
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let onDismiss {
                    Button("完成", action: onDismiss)
                }
                if !semesters.isEmpty {
                    Menu {
                        ForEach(semesters, id: \.0) { code, label in
                            Button {
                                xnxqh = code
                                if !selectedLabel.isEmpty || !keyword.trimmingCharacters(in: .whitespaces).isEmpty {
                                    Task { await fetchSchedule() }
                                }
                            } label: {
                                Label(label, systemImage: xnxqh == code ? "checkmark" : "")
                            }
                        }
                    } label: {
                        Image(systemName: "calendar.badge.clock")
                    }
                }
                ExportMenu(table: table, week1: week1) { msg in
                    showToast(msg)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let t = toast {
                Text(t)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .liquidGlassPill(interactive: false)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task {
            kind = initialKind
            let prefill = initialName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefill.isEmpty && keyword.isEmpty {
                keyword = prefill
            }
            await loadMeta()
            if autoQuery && !prefill.isEmpty {
                await runDirectSearchOrPickFirst()
            }
        }
    }

    private var filterHeader: some View {
        VStack(spacing: 8) {
            Picker("查询维度", selection: $kind) {
                ForEach(LookupKind.allCases, id: \.self) { k in
                    Text(k.rawValue).tag(k)
                }
            }
            .pickerStyle(.segmented)

            if !table.courses.isEmpty {
                HStack(spacing: 10) {
                    Picker("视图", selection: $displayMode) {
                        ForEach(IOSScheduleDisplayMode.allCases, id: \.self) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 168)

                    Spacer()

                    Menu {
                        Button("全部周次") { week = 0 }
                        ForEach(1...20, id: \.self) { w in
                            Button("第 \(w) 周") { week = w }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(week == 0 ? "全部周次" : "第 \(week) 周")
                            Image(systemName: "chevron.up.chevron.down").font(.caption2)
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                    }
                    .liquidGlassPill(interactive: true)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var suggestionList: some View {
        List(suggestions) { item in
            Button {
                selectedLabel = item.label
                selectedValue = item.value
                keyword = item.label
                suggestions = []
                Task { await fetchSchedule() }
            } label: {
                HStack {
                    Text(item.label)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "arrow.up.forward.circle")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - 网络与联想查询
    private func loadMeta() async {
        async let pageReq = Net.get("/jsxsd/kbcx/kbxx_teacher")
        async let zlReq = Net.get("/jsxsd/jxzl/jxzl_query")
        if let html = try? await pageReq {
            let list = TimetableParse.semesters(html, selectName: "xnxqh")
            if !list.isEmpty {
                semesters = list
                if xnxqh.isEmpty { xnxqh = list.first?.0 ?? "" }
            }
        }
        if week1 == nil, let zl = try? await zlReq {
            week1 = TimetableParse.week1(zl)
        }
    }

    private func scheduleSuggest(for q: String) {
        suggestTask?.cancel()
        let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != selectedLabel else {
            suggestions = []
            return
        }
        let activeKind = kind
        suggestTask = Task {
            try? await Task.sleep(nanoseconds: 240_000_000)
            guard !Task.isCancelled else { return }
            let list = await fetchSuggestions(trimmed, for: activeKind)
            guard !Task.isCancelled else { return }
            if activeKind == kind {
                suggestions = list
            }
        }
    }

    private func fetchSuggestions(_ q: String, for targetKind: LookupKind) async -> [Suggestion] {
        let path: String
        let param: String
        switch targetKind {
        case .teacher: path = "/jsxsd/kbcx/queryJs"; param = "skjs"
        case .klass: path = "/jsxsd/kbcx/querySkbj"; param = "skbj"
        case .classroom: path = "/jsxsd/kbcx/queryJs2"; param = "skjs"
        case .course: path = "/jsxsd/kbcx/queryKc"; param = "kcmc"
        }
        guard let raw = try? await Net.post(path, form: [param: q, "maxRow": "15"]),
              let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["list"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { row in
            switch targetKind {
            case .teacher:
                guard let id = row["jg0101id"] as? String, let label = row["jsxm"] as? String else { return nil }
                return Suggestion(label: label, value: id)
            case .klass:
                guard let id = row["xx04id"] as? String, let label = row["bj"] as? String else { return nil }
                return Suggestion(label: label, value: id)
            case .classroom:
                guard let id = row["jsid"] as? String, let label = row["jsmc"] as? String else { return nil }
                return Suggestion(label: label, value: id)
            case .course:
                guard let id = row["jx02id"] as? String, let label = row["kcmc"] as? String else { return nil }
                return Suggestion(label: label, value: id)
            }
        }
    }

    private func runDirectSearchOrPickFirst() async {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if suggestions.isEmpty {
            suggestions = await fetchSuggestions(q, for: kind)
        }
        if let first = suggestions.first {
            selectedLabel = first.label
            selectedValue = first.value
            keyword = first.label
            suggestions = []
        } else {
            selectedLabel = q
            selectedValue = ""
        }
        await fetchSchedule()
    }

    private func fetchSchedule() async {
        let key = (selectedLabel.isEmpty ? keyword : selectedLabel).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        busy = true
        error = nil
        defer { busy = false }

        let path: String
        var form: [String: String] = [:]
        switch kind {
        case .teacher:
            path = "/jsxsd/kbcx/kbxx_teacher_ifr"
            form["skjs"] = key
            if !selectedValue.isEmpty { form["skjsid"] = selectedValue }
            if !xnxqh.isEmpty { form["xnxqid"] = xnxqh }
        case .klass:
            path = "/jsxsd/kbcx/kbxx_xzb_ifr"
            form["skbj"] = key
            if !selectedValue.isEmpty { form["skbjid"] = selectedValue }
            if !xnxqh.isEmpty { form["xnxqh"] = xnxqh }
        case .classroom:
            path = "/jsxsd/kbcx/kbxx_classroom_ifr"
            form["skjs"] = key
            if !selectedValue.isEmpty { form["skjsid"] = selectedValue }
            if !xnxqh.isEmpty { form["xnxqh"] = xnxqh }
        case .course:
            path = "/jsxsd/kbcx/kbxx_kc_ifr"
            let cleanName = key.replacingOccurrences(of: "^\\([^)]+\\)", with: "", options: .regularExpression)
            form["kcmc"] = cleanName
            if !selectedValue.isEmpty { form["kcid"] = selectedValue }
            if !xnxqh.isEmpty { form["xnxqh"] = xnxqh }
        }

        do {
            let html = try await Net.post(path, form: form)
            table = TimetableParse.parseTeacherIfr(html)
            if table.courses.isEmpty {
                error = "未查询到「\(key)」，请尝试从联想列表中选择或切换学期"
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func showToast(_ msg: String) {
        withAnimation { toast = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
            withAnimation { if toast == msg { toast = nil } }
        }
    }
}
