import SwiftUI

/// 授课与课务拓展专属原生视图：
/// 1) 选课学生增加 (/kbxx/xkxszj_list) —— 查看开课班级并下钻学生名单（只读）
/// 2) 学生退课审核 (/kbxx/xstksh_list) —— 退课申请列表（审批写入已锁定）
/// 3) 教学进度管理 (/kbxx/skjhcx -> /jsxsd/kbxx/skjhxx)
/// 4) 教学安排查询 (/kbxx/jxapcx -> /jsxsd/kbxx/jxapxx)

enum TeachingOpsMode: Hashable {
    case courseSelectionAdd
    case dropAudit
    case teachingProgress
    case teachingArrangement
}

struct TeachingOpsView: View {
    let mode: TeachingOpsMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .courseSelectionAdd:
            CourseSelectionAddView(onOpenWeb: onOpenWeb)
        case .dropAudit:
            StudentDropAuditView(onOpenWeb: onOpenWeb)
        case .teachingProgress:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "教学进度管理",
                    subtitle: "按学年学期、开课院系与课程检索授课计划",
                    icon: "chart.line.uptrend.xyaxis",
                    tint: .blue,
                    entryPath: "/kbxx/skjhcx",
                    queryPath: "/jsxsd/kbxx/skjhxx",
                    requiredFields: ["xnxqid": "学年学期"],
                    autoQueryOnLoad: true
                ),
                onOpenWeb: onOpenWeb
            )
        case .teachingArrangement:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "教学安排查询",
                    subtitle: "教学通知单、周学时分布与班级选课详情",
                    icon: "calendar.day.timeline.left",
                    tint: .indigo,
                    entryPath: "/kbxx/jxapcx",
                    queryPath: "/jsxsd/kbxx/jxapxx",
                    requiredFields: ["xnxqid": "学年学期"],
                    autoQueryOnLoad: true
                ),
                onOpenWeb: onOpenWeb
            )
        }
    }
}

private struct CourseSelectionAddView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var keyword = ""
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "选课学生增加",
                subtitle: "查看本学期授课教学班与已选学生名单（增删操作已只读锁定）",
                icon: "person.badge.plus",
                tint: .blue,
                busy: loading,
                webPath: "/kbxx/xkxszj_list",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await query() } }
            )

            ReadOnlySafetyBanner(message: "可自由检索教学班与查看「选课人数」对应学生名单；增加/退选学生操作需切换网页模式执行。") {
                onOpenWeb("/kbxx/xkxszj_list")
            }
            .padding(.horizontal, 20)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { filterControls; Spacer() }
                VStack(alignment: .leading, spacing: 8) { filterControls }
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载授课班级…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/kbxx/xkxszj_list",
                    onRetry: { Task { await loadInitial() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: "选课学生增加",
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await query() } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(
                            title: "教学班选课名单（\(linkTitle)人）",
                            path: href,
                            readOnlyReason: "当前为教学班已选学生名单只读视图；增删操作请切换网页模式。"
                        )
                    }
                )
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadInitial() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var filterControls: some View {
        HStack(spacing: 10) {
            if !semesters.isEmpty {
                Picker("学期", selection: $selectedSemester) {
                    ForEach(semesters) { opt in
                        Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .onChange(of: selectedSemester) { _, _ in Task { await query() } }
            }
            TextField("课程编号或课程名称", text: $keyword)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 160, maxWidth: 240)
                .onSubmit { Task { await query() } }
            Button("查询") { Task { await query() } }
                .buttonStyle(.borderedProminent)
                .disabled(loading)
        }
    }

    private func loadInitial() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/kbxx/xkxszj_list")
            apply(html)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }

    private func query() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/kbxx/xkxszj_list", form: [
                "xnxq01id": selectedSemester,
                "kcxx": keyword,
                "backKbjcmsid": "",
            ])
            apply(html)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }

    private func apply(_ html: String) {
        if let f = HTMLFormParser.parseForms(html).first {
            if let sem = f.fields.first(where: { $0.name == "xnxq01id" }), !sem.options.isEmpty {
                semesters = sem.options
                if selectedSemester.isEmpty { selectedSemester = sem.value }
            }
        }
        table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
    }
}

private struct StudentDropAuditView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "学生退课审核",
                subtitle: "查看待审核的学生退课申请列表",
                icon: "person.crop.circle.badge.minus",
                tint: .orange,
                busy: loading,
                webPath: "/kbxx/xstksh_list",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await load() } }
            )

            ReadOnlySafetyBanner(message: "安全保护：同意/驳回退课审核涉及教学状态变更，原生端仅提供只读列表查阅，不发送审核写入请求。") {
                onOpenWeb("/kbxx/xstksh_list")
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载退课审核列表…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/kbxx/xstksh_list",
                    onRetry: { Task { await load() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: "学生退课审核",
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await load() } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await load() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/kbxx/xstksh_list")
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}
