import SwiftUI

/// 学生成绩全模块专属原生套件（与现有 成绩登分册 ScoreBookView 并列，覆盖其余 5 项）：
/// 1) 学生成绩录入 (/cjgl/cjlrcx -> /jsxsd/cjgl/cjlr_list.do) —— 仅只读查看开放批次与待录课程，不提交成绩
/// 2) 成绩修改管理 (/cjgl/cjxggl_query -> /jsxsd/cjgl/cjxggl_list)
/// 3) 班级成绩查看 (/cjgl/bjcjck_query -> /jsxsd/cjgl/bjcjck_list) —— 支持 院系/年级/专业/班级 级联
/// 4) 成绩确认初审 (/jsjx/js_cjqr_query -> /jsxsd/jsjx/js_cjqr_list)
/// 5) 过程成绩管理 (/cjgl/pscjlr_list.do)

enum GradesMode: Hashable {
    case gradeEntry
    case gradeModify
    case classGradeLookup
    case gradeConfirmReview
    case processGradeManage
}

struct GradesSuiteView: View {
    let mode: GradesMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .gradeEntry:
            GradeEntryHubView(onOpenWeb: onOpenWeb)
        case .gradeModify:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "成绩修改管理",
                    subtitle: "检索成绩更正申请、修改前后分数与审批状态",
                    icon: "pencil.and.outline",
                    tint: .pink,
                    entryPath: "/cjgl/cjxggl_query",
                    queryPath: "/jsxsd/cjgl/cjxggl_list",
                    autoQueryOnLoad: true
                ),
                onOpenWeb: onOpenWeb
            )
        case .classGradeLookup:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "班级成绩查看",
                    subtitle: "按院系、年级、专业与行政班联查班级成绩",
                    icon: "tablecells",
                    tint: .pink,
                    entryPath: "/cjgl/bjcjck_query",
                    queryPath: "/jsxsd/cjgl/bjcjck_list",
                    cascadeFields: ["xsyx", "xsnj", "xszy"],
                    requiredFields: ["xzbh": "行政班"],
                    autoQueryOnLoad: false
                ),
                onOpenWeb: onOpenWeb
            )
        case .gradeConfirmReview:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "成绩确认初审",
                    subtitle: "按学年学期及学号/姓名查询成绩确认初审记录",
                    icon: "checkmark.rectangle",
                    tint: .pink,
                    entryPath: "/jsjx/js_cjqr_query",
                    queryPath: "/jsxsd/jsjx/js_cjqr_list",
                    autoQueryOnLoad: true
                ),
                onOpenWeb: onOpenWeb
            )
        case .processGradeManage:
            ProcessGradeView(onOpenWeb: onOpenWeb)
        }
    }
}

private struct GradeEntryHubView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "学生成绩录入",
                subtitle: "查看当前开放的成绩录入活动；点击「进入」可只读浏览课程名单",
                icon: "square.and.pencil",
                tint: .pink,
                busy: loading,
                webPath: "/cjgl/cjlrcx",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await query() } }
            )

            ReadOnlySafetyBanner(message: "安全保护：成绩保存与送审会永久写入教务成绩库，原生端仅提供活动与待录课程的只读查阅，实际打分请切网页模式。") {
                onOpenWeb("/cjgl/cjlrcx")
            }
            .padding(.horizontal, 20)

            HStack(spacing: 10) {
                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters) { opt in
                            Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                    .onChange(of: selectedSemester) { _, _ in Task { await query() } }
                }
                Button("查询开放活动") { Task { await query() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(loading)
                Spacer()
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在查询成绩录入活动…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/cjgl/cjlrcx",
                    onRetry: { Task { await loadInitial() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: "成绩录入活动",
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await query() } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(
                            title: "录入课程列表（只读）",
                            path: href,
                            readOnlyReason: "当前以只读 GET 加载该成绩录入批次下的课程与学生结构，不执行成绩保存/送审请求。"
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

    private func loadInitial() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/cjgl/cjlrcx")
            if let f = HTMLFormParser.parseForms(html).first,
               let sem = f.fields.first(where: { $0.name == "xnxqid" }) {
                semesters = sem.options
                // 优先与原页 JS 一致选中首个非空学年学期
                if selectedSemester.isEmpty {
                    selectedSemester = sem.options.first(where: { !$0.value.isEmpty })?.value ?? sem.value
                }
            }
            await query()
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
            let html = try await Net.post("/jsxsd/cjgl/cjlr_list.do", form: ["xnxqid": selectedSemester])
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

private struct ProcessGradeView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "过程成绩管理",
                subtitle: "按学期查看各授课班级过程考核成绩提交/审核状态",
                icon: "slider.horizontal.below.rectangle",
                tint: .pink,
                busy: loading,
                webPath: "/cjgl/pscjlr_list.do",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(semester: selectedSemester) } }
            )

            ReadOnlySafetyBanner(message: "安全保护：撤回或修改过程成绩操作已在原生端锁定为只读，仅展示课程审核状态与只读明细。") {
                onOpenWeb("/cjgl/pscjlr_list.do")
            }
            .padding(.horizontal, 20)

            HStack(spacing: 10) {
                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters) { opt in
                            Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 160)
                    .onChange(of: selectedSemester) { _, v in Task { await fetch(semester: v) } }
                }
                Spacer()
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载过程成绩课程…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/cjgl/pscjlr_list.do",
                    onRetry: { Task { await fetch(semester: selectedSemester) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: "过程成绩管理",
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await fetch(semester: selectedSemester) } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await fetch(semester: nil) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private func fetch(semester: String?) async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let query = (semester?.isEmpty == false) ? ["xnxqid": semester!] : nil
            let html = try await Net.get("/cjgl/pscjlr_list.do", query: query)
            if let f = HTMLFormParser.parseForms(html).first,
               let sem = f.fields.first(where: { $0.name == "xnxqid" }), !sem.options.isEmpty {
                semesters = sem.options
                if selectedSemester.isEmpty { selectedSemester = sem.value }
            }
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}
