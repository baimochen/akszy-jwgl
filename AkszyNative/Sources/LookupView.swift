import SwiftUI

/// 4 合 1 查课表（教师 / 班级 / 教室 / 课程），支持输入提示下拉与导出
struct LookupView: View {
    typealias Kind = LookupKind

    struct Suggestion: Identifiable, Hashable {
        let id: String
        let label: String
    }

    var initialKind: Kind = .teacher
    var initialName: String = ""
    var autoQuery: Bool = false
    var onDismiss: (() -> Void)? = nil

    @EnvironmentObject var auth: Auth
    @State private var kind: Kind = .teacher
    @State private var name = ""
    @State private var selectedID = ""
    @State private var suggestions: [Suggestion] = []
    @State private var showSuggestions = false
    @State private var suppressAutocomplete = false
    @State private var suggestTask: Task<Void, Never>?

    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var table = KBTable()
    @State private var week = 0
    @State private var loading = false
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var week1: Date?
    @State private var toast = ""
    @State private var showToast = false
    @FocusState private var inputFocused: Bool

    private var placeholder: String {
        switch kind {
        case .teacher: return "教师姓名或工号，如 张老师"
        case .klass: return "班级名，如 网络26301"
        case .classroom: return "教室名称，如 博远楼102"
        case .course: return "课程名称，如 Windows"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 第一行：标题 + 类型切换 + 导出
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("查课表").font(AppFont.f(20, .bold))
                    kindPicker
                    Spacer()
                    ExportMenu(table: table, week1: week1) { msg in
                        toast = msg
                        showToast = true
                    }
                    if let onDismiss {
                        Button("完成", action: onDismiss)
                            .buttonStyle(.bordered)
                            .keyboardShortcut(.cancelAction)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("查课表").font(AppFont.f(20, .bold))
                        Spacer()
                        ExportMenu(table: table, week1: week1) { msg in
                            toast = msg
                            showToast = true
                        }
                        if let onDismiss {
                            Button("完成", action: onDismiss)
                                .buttonStyle(.bordered)
                                .keyboardShortcut(.cancelAction)
                        }
                    }
                    kindPicker
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            // 第二行：学期 + 输入框（含下拉提示）+ 查询 + 周次切换
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    searchCluster
                    Spacer()
                    if !table.courses.isEmpty { weekCluster }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        searchCluster
                        Spacer()
                    }
                    if !table.courses.isEmpty {
                        HStack {
                            weekCluster
                            Spacer()
                        }
                    }
                }
            }
            .padding(.horizontal, 20)

            #if os(iOS)
            if showSuggestions && !suggestions.isEmpty {
                suggestionList
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.12)))
                    .padding(.horizontal, 20)
            }
            #endif

            if loading {
                Spacer(); ProgressView("正在查询…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    if sessionExpired {
                        Button("重新登录") { auth.logout() }
                            .buttonStyle(.borderedProminent)
                    }
                }.frame(maxWidth: .infinity)
                Spacer()
            } else if table.courses.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "person.text.rectangle").font(AppFont.f(30)).foregroundStyle(.secondary)
                    Text("支持按教师、班级、教室、课程查课表，输入关键字即可弹出候选下拉")
                        .font(AppFont.f(13)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity)
                Spacer()
            } else {
                HStack(spacing: 12) {
                    Text("共 \(table.courses.count) 个排课")
                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                    if week > 0 {
                        Text("第 \(week) 周上 \(table.courses.filter { $0.weekSet.contains(week) }.count) 个")
                            .font(AppFont.f(11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)

                ScheduleGrid(days: table.days, periods: table.periods,
                             courses: table.courses, week: week,
                             currentWeek: week1 != nil ? currentWeek : nil,
                             week1: week1)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
            }
        }
        .task {
            kind = initialKind
            let prefill = initialName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefill.isEmpty && name.isEmpty {
                suppressAutocomplete = true
                name = prefill
            }
            await loadInitialMeta()
            if autoQuery && !prefill.isEmpty {
                let matched = await fetchSuggestions(prefill, kind: kind)
                if let exact = matched.first(where: { $0.label == prefill }) ?? matched.first {
                    selectedID = exact.id
                    suppressAutocomplete = true
                    name = exact.label
                }
                await query()
            }
        }
        .onChange(of: initialKind) { _, newKind in
            kind = newKind
            table = KBTable()
            error = nil
            selectedID = ""
            suggestions = []
            showSuggestions = false
        }
        .alert(toast, isPresented: $showToast) { Button("好") {} }
    }

    private var kindPicker: some View {
        Picker("", selection: $kind) {
            ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 210)
        .onChange(of: kind) { _, _ in
            table = KBTable()
            error = nil
            selectedID = ""
            suggestions = []
            showSuggestions = false
        }
    }

    private var searchCluster: some View {
        HStack(spacing: 8) {
            if !semesters.isEmpty {
                Picker("", selection: $selectedSemester) {
                    ForEach(semesters, id: \.0) { sem in
                        Text(sem.1).tag(sem.0)
                    }
                }
                .labelsHidden()
                .frame(width: 124)
                .onChange(of: selectedSemester) { _, _ in
                    if !name.trimmingCharacters(in: .whitespaces).isEmpty && !table.courses.isEmpty {
                        Task { await query() }
                    }
                }
            }

            TextField(placeholder, text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 160, maxWidth: 230)
                .focused($inputFocused)
                .onChange(of: name) { _, newValue in
                    if suppressAutocomplete {
                        suppressAutocomplete = false
                        return
                    }
                    selectedID = ""
                    scheduleAutocomplete(for: newValue)
                }
                .onSubmit {
                    showSuggestions = false
                    Task { await query() }
                }
                #if os(macOS)
                .popover(isPresented: $showSuggestions, arrowEdge: .bottom) {
                    suggestionList
                }
                #endif

            Button("查询") {
                showSuggestions = false
                Task { await query() }
            }
            .buttonStyle(.borderedProminent)
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || loading)
        }
    }

    private var weekCluster: some View {
        HStack(spacing: 4) {
            Button {
                week = week <= 1 ? 0 : week - 1
            } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.bordered)
                .disabled(week == 0)

            Picker("", selection: $week) {
                Text("本学期").tag(0)
                ForEach(1...maxWeek, id: \.self) { Text("第 \($0) 周").tag($0) }
            }
            .labelsHidden().frame(width: 96)

            Button {
                week = min(maxWeek, week + 1)
            } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.bordered)
                .disabled(week >= maxWeek)

            if week1 != nil {
                Button("本周") { week = min(maxWeek, currentWeek) }
                    .buttonStyle(.bordered)
                    .disabled(week == min(maxWeek, currentWeek))
            }
        }
    }

    private var suggestionList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { idx, item in
                Button {
                    pickSuggestion(item)
                } label: {
                    HStack {
                        Text(item.label)
                            .font(AppFont.f(12))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if idx < suggestions.count - 1 {
                    Divider()
                }
            }
        }
        .frame(width: 260)
        .padding(.vertical, 4)
    }

    private func pickSuggestion(_ item: Suggestion) {
        suppressAutocomplete = true
        name = item.label
        selectedID = item.id
        showSuggestions = false
        suggestions = []
        Task { await query() }
    }

    private func scheduleAutocomplete(for raw: String) {
        suggestTask?.cancel()
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            suggestions = []
            showSuggestions = false
            return
        }
        let activeKind = kind
        suggestTask = Task {
            try? await Task.sleep(nanoseconds: 240_000_000)
            guard !Task.isCancelled else { return }
            let list = await fetchSuggestions(q, kind: activeKind)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if activeKind == kind && inputFocused {
                    suggestions = list
                    showSuggestions = !list.isEmpty
                }
            }
        }
    }

    private func fetchSuggestions(_ q: String, kind: Kind) async -> [Suggestion] {
        let path: String
        let param: String
        switch kind {
        case .teacher: path = "/jsxsd/kbcx/queryJs"; param = "skjs"
        case .klass: path = "/jsxsd/kbcx/querySkbj"; param = "skbj"
        case .classroom: path = "/jsxsd/kbcx/queryJs2"; param = "skjs"
        case .course: path = "/jsxsd/kbcx/queryKc"; param = "kcmc"
        }
        guard let raw = try? await Net.post(path, form: [param: q, "maxRow": "10"]),
              let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["list"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { row in
            switch kind {
            case .teacher:
                guard let id = row["jg0101id"] as? String, let label = row["jsxm"] as? String else { return nil }
                return Suggestion(id: id, label: label)
            case .klass:
                guard let id = row["xx04id"] as? String, let label = row["bj"] as? String else { return nil }
                return Suggestion(id: id, label: label)
            case .classroom:
                guard let id = row["jsid"] as? String, let label = row["jsmc"] as? String else { return nil }
                return Suggestion(id: id, label: label)
            case .course:
                guard let id = row["jx02id"] as? String, let label = row["kcmc"] as? String else { return nil }
                return Suggestion(id: id, label: label)
            }
        }
    }

    private var currentWeek: Int {
        guard let d = week1 else { return 0 }
        let days = Calendar.current.dateComponents([.day], from: d, to: Date()).day ?? 0
        return max(1, days / 7 + 1)
    }

    private var maxWeek: Int {
        max(table.courses.compactMap { $0.weekSet.max() }.max() ?? 18, 18)
    }

    private func loadInitialMeta() async {
        if semesters.isEmpty, let html = try? await Net.get("/jsxsd/kbcx/kbxx_teacher") {
            let list = TimetableParse.semesters(html, selectName: "xnxqh")
            if !list.isEmpty {
                semesters = list
                if selectedSemester.isEmpty {
                    selectedSemester = list.first?.0 ?? ""
                }
            }
        }
        if week1 == nil, let whtml = try? await Net.get("/jsxsd/jxzl/jxzl_query") {
            week1 = TimetableParse.week1(whtml)
        }
    }

    private func query() async {
        let key = name.trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty else { return }
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }

        let path: String
        var form: [String: String] = [:]

        switch kind {
        case .teacher:
            path = "/jsxsd/kbcx/kbxx_teacher_ifr"
            form["skjs"] = key
            if !selectedID.isEmpty { form["skjsid"] = selectedID }
            if !selectedSemester.isEmpty { form["xnxqid"] = selectedSemester }
        case .klass:
            path = "/jsxsd/kbcx/kbxx_xzb_ifr"
            form["skbj"] = key
            if !selectedID.isEmpty { form["skbjid"] = selectedID }
            if !selectedSemester.isEmpty { form["xnxqh"] = selectedSemester }
        case .classroom:
            path = "/jsxsd/kbcx/kbxx_classroom_ifr"
            form["skjs"] = key
            if !selectedID.isEmpty { form["skjsid"] = selectedID }
            if !selectedSemester.isEmpty { form["xnxqh"] = selectedSemester }
        case .course:
            path = "/jsxsd/kbcx/kbxx_kc_ifr"
            // queryKc 返回 "(编号)课程名"，若直接查无结果也可保留完整或去前缀
            let cleanName = key.replacingOccurrences(of: "^\\([^)]+\\)", with: "", options: .regularExpression)
            form["kcmc"] = cleanName
            if !selectedID.isEmpty { form["kcid"] = selectedID }
            if !selectedSemester.isEmpty { form["xnxqh"] = selectedSemester }
        }

        do {
            let html = try await Net.post(path, form: form)
            let t = TimetableParse.parseTeacherIfr(html)
            if t.courses.isEmpty {
                error = "没查到「\(key)」，可从下拉提示中选择或确认本学期有排课"
                table = KBTable()
            } else {
                table = t
                if week1 == nil {
                    if let whtml = try? await Net.get("/jsxsd/jxzl/jxzl_query") {
                        week1 = TimetableParse.week1(whtml)
                    }
                }
                week = week1 != nil ? min(maxWeek, currentWeek) : 0
                diag("查课表(\(kind.rawValue)) \(key): \(t.courses.count) 门，第 \(week) 周")
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}
