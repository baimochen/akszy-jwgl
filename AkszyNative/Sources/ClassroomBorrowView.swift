import SwiftUI

/// 教室借用申请 & 借用记录原生页（支持查看借用记录、筛选全部空闲教室、下钻详情及口令解锁后的申请表单）
struct ClassroomBorrowView: View {
    enum Tab: String, CaseIterable {
        case records = "借用记录"
        case apply = "可用教室查询"
    }

    @EnvironmentObject var auth: Auth
    var initialTab: Tab = .records
    var onOpenWeb: (String) -> Void = { _ in }

    @State private var tab: Tab = .records
    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""

    @State private var recordsTable = HTMLTable()
    @State private var applyTableFull = HTMLTable()
    @State private var showAllApplyRows = false
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    // 借用筛选（对应 jsjy_query）
    @State private var campuses: [(String, String)] = [("", "全部校区")]
    @State private var selectedCampus = ""
    @State private var roomTypes: [(String, String)] = [("", "全部类型")]
    @State private var selectedRoomType = ""

    private var activeApplyTable: HTMLTable {
        if showAllApplyRows || applyTableFull.rows.count <= 200 {
            return applyTableFull
        }
        return HTMLTable(
            headers: applyTableFull.headers,
            rows: Array(applyTableFull.rows.prefix(200)),
            cellLinks: Array(applyTableFull.cellLinks.prefix(200)),
            cellActionLinks: Array(applyTableFull.cellActionLinks.prefix(200)),
            isEmptyResult: applyTableFull.isEmptyResult
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("教室借用").font(AppFont.f(20, .bold))
                    tabAndSemPickers
                    Spacer()
                    actionButtons
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("教室借用").font(AppFont.f(20, .bold))
                        Spacer()
                        actionButtons
                    }
                    HStack {
                        tabAndSemPickers
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            if tab == .apply {
                ReadOnlySafetyBanner(message: "安全只读模式：可按校区与教室类型查询全部场地并点开详情预览；如需真实提交借用单，请切换「网页模式」或解锁隐藏口令。") {
                    onOpenWeb("/kbxx/jsjy_query")
                }
                .padding(.horizontal, 20)

                HStack(spacing: 8) {
                    applyFilters
                    Spacer()
                    if applyTableFull.rows.count > 200 {
                        Button(showAllApplyRows ? "仅显示前 200 行" : "加载全部（共 \(applyTableFull.rows.count) 行）") {
                            showAllApplyRows.toggle()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 20)
            }

            if loading {
                Spacer(); ProgressView("正在查询…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await loadCurrentTab() } }
                        if sessionExpired {
                            Button("重新登录") { auth.logout() }.buttonStyle(.borderedProminent)
                        }
                    }
                }.frame(maxWidth: .infinity)
                Spacer()
            } else {
                let activeTable = tab == .records ? recordsTable : activeApplyTable
                NativeTableView(
                    title: tab == .records ? "教室借用记录" : "可用教室列表",
                    table: activeTable,
                    showHeader: false,
                    searchable: true,
                    exportable: true,
                    onRefresh: { Task { await loadCurrentTab() } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            tab = initialTab
            await bootstrap()
        }
        .onChange(of: initialTab) { _, newTab in
            tab = newTab
            Task { await loadCurrentTab() }
        }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var tabAndSemPickers: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Picker("", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
                .onChange(of: tab) { _, _ in Task { await loadCurrentTab() } }

                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden()
                    .frame(width: 125)
                    .onChange(of: selectedSemester) { _, _ in Task { await loadCurrentTab() } }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Picker("", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .onChange(of: tab) { _, _ in Task { await loadCurrentTab() } }

                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onChange(of: selectedSemester) { _, _ in Task { await loadCurrentTab() } }
                }
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 8) {
            Button {
                onOpenWeb(tab == .records ? "/kbxx/jsjyjl_query" : "/kbxx/jsjy_query")
            } label: {
                Label("网页模式", systemImage: "globe")
            }
            .buttonStyle(.bordered)

            Button { Task { await loadCurrentTab() } } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(loading)
        }
    }

    private var applyFilters: some View {
        HStack(spacing: 8) {
            if campuses.count > 1 {
                Picker("校区", selection: $selectedCampus) {
                    ForEach(campuses, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden().frame(width: 115)
            }
            if roomTypes.count > 1 {
                Picker("类型", selection: $selectedRoomType) {
                    ForEach(roomTypes, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden().frame(width: 115)
            }
            Button("筛选") { Task { await loadApplyQuery() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
    }

    private func bootstrap() async {
        loading = true
        if let html = try? await Net.get("/jsxsd/kbxx/jsjy_query") {
            let sems = TimetableParse.semesters(html, selectName: "xnxqh")
            if !sems.isEmpty {
                semesters = sems
                selectedSemester = HTMLTable.groupMatches("<option[^>]*value=[\"']([^\"']+)[\"'][^>]*selected", html).first?[safe: 1]
                    ?? sems.first?.0 ?? ""
            }
            let cs = TimetableParse.semesters(html, selectName: "xqid")
            if !cs.isEmpty { campuses = [("", "全部校区")] + cs }
            let ts = TimetableParse.semesters(html, selectName: "jslx")
            if !ts.isEmpty { roomTypes = [("", "全部类型")] + ts }
        }
        await loadCurrentTab()
    }

    private func loadCurrentTab() async {
        if tab == .records {
            await loadRecords()
        } else {
            await loadApplyQuery()
        }
    }

    private func loadRecords() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/kbxx/jsjyjl_list", form: [
                "xnxqh": selectedSemester,
            ])
            recordsTable = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }

    private func loadApplyQuery() async {
        loading = true
        error = nil
        sessionExpired = false
        showAllApplyRows = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/kbxx/jsjy_query2", form: [
                "xnxqh": selectedSemester,
                "xqid": selectedCampus,
                "jslx": selectedRoomType,
            ])
            applyTableFull = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}
