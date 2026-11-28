import SwiftUI

/// 考试事务完整原生套件（覆盖全部 5 项考试功能）：
/// 1) 随堂考试申请 (/jskw/stkssqxx) —— 双表展示（可申请课程 + 已申请记录），点"申请"仅 GET 打开只读表单预览
/// 2) 考务安排查询 (/jskw/jskwap_query -> /jsxsd/jskw/jskwap_list)
/// 3) 课程考试安排查询 (/jskw/jskckwap_query -> /jsxsd/jskw/jskckwap_list)
/// 4) 考试信息查询 (/jskw/jsxxap_query -> /jsxsd/jskw/jsxxap_list)
/// 5) 随堂考试查询 (/jskw/stk_query -> /jsxsd/jskw/stk_list)

enum ExamMode: Hashable {
    case classroomExamApply
    case invigilationPlan
    case courseExamPlan
    case examInfoQuery
    case classroomExamQuery
}

struct ExamSuiteView: View {
    let mode: ExamMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .classroomExamApply:
            ClassroomExamApplyView(onOpenWeb: onOpenWeb)
        case .invigilationPlan:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "考务安排查询",
                    subtitle: "查看个人监考/领卷与考场分配安排",
                    icon: "eye",
                    tint: .orange,
                    entryPath: "/jskw/jskwap_query",
                    queryPath: "/jsxsd/jskw/jskwap_list",
                    derivedLabelFields: ["xqlbmc": "xqlb"],
                    autoQueryOnLoad: true
                ),
                onOpenWeb: onOpenWeb
            )
        case .courseExamPlan:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "课程考试安排查询",
                    subtitle: "按学期和考期类别查询所授课程考试与监考人员",
                    icon: "doc.plaintext",
                    tint: .orange,
                    entryPath: "/jskw/jskckwap_query",
                    queryPath: "/jsxsd/jskw/jskckwap_list",
                    derivedLabelFields: ["xqlbmc": "xqlb"],
                    autoQueryOnLoad: true
                ),
                onOpenWeb: onOpenWeb
            )
        case .examInfoQuery:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "考试信息查询",
                    subtitle: "课程考试时间、地点、场次与主考教师查询",
                    icon: "info.circle",
                    tint: .orange,
                    entryPath: "/jskw/jsxxap_query",
                    queryPath: "/jsxsd/jskw/jsxxap_list",
                    derivedLabelFields: ["xqlbmc": "xqlb"],
                    autoQueryOnLoad: true
                ),
                onOpenWeb: onOpenWeb
            )
        case .classroomExamQuery:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "随堂考试查询",
                    subtitle: "查询已提交并审批的随堂考试日程安排",
                    icon: "magnifyingglass",
                    tint: .orange,
                    entryPath: "/jskw/stk_query",
                    queryPath: "/jsxsd/jskw/stk_list",
                    derivedLabelFields: ["xqlbmc": "xqlb"],
                    autoQueryOnLoad: true,
                    hasFineReportNote: true
                ),
                onOpenWeb: onOpenWeb
            )
        }
    }
}

private struct ClassroomExamApplyView: View {
    enum Tab: String, CaseIterable {
        case eligible = "可申请随堂考课程"
        case submitted = "已申请随堂考记录"
    }

    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var tab: Tab = .eligible
    @State private var eligibleTable = HTMLTable()
    @State private var appliedTable = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "随堂考试申请",
                subtitle: "同屏切换可申请课程与已申请记录；点「申请」可只读预览填报表单",
                icon: "square.and.pencil",
                tint: .orange,
                busy: loading,
                webPath: "/jskw/stkssqxx",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await load() } }
            )

            ReadOnlySafetyBanner(message: "安全保护：可点击课程行尾的「申请」仅以 GET 预览考试申请字段，不会向教务提交真实随堂考试申请。") {
                onOpenWeb("/jskw/stkssqxx")
            }
            .padding(.horizontal, 20)

            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { t in
                    let count = (t == .eligible ? eligibleTable.rows.count : appliedTable.rows.count)
                    Text("\(t.rawValue) (\(count))").tag(t)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 420)
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载随堂考试课程…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/jskw/stkssqxx",
                    onRetry: { Task { await load() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                let current = (tab == .eligible) ? eligibleTable : appliedTable
                NativeTableView(
                    title: tab.rawValue,
                    table: current,
                    showHeader: false,
                    onRefresh: { Task { await load() } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(
                            title: "随堂考试\(linkTitle)（只读预览）",
                            path: href,
                            readOnlyReason: "安全保护：已载入当前课程的随堂考试申请表结构供查看和参数预览，不发送真实提交请求。"
                        )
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
            let html = try await Net.get("/jskw/stkssqxx")
            let all = HTMLTable.parseAll(html)
            eligibleTable = all.first ?? HTMLTable(isEmptyResult: true)
            appliedTable = all.count > 1 ? all[1] : HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}
