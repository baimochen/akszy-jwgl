import SwiftUI

/// 评价、工作量、教材、教学成果与实习实训专属原生套件（覆盖 9 项）：
/// 1) 教师教学评价 (/jspj/jspj_find.do)
/// 2) 评价结果查询 (/jspj/pjjg_list.do) —— 双表联动展示（课程类别统计 + 课程明细）
/// 3) 工作量查询 (/jxgzl/jsgzl_find -> /jsxsd/jxgzl/jsgzl_list) —— 学期级联计算范围 + 非教学工作量预览
/// 4) 教材书目增加 (/view/njcgl/jcsm_sq.jsp)
/// 5) 教师教材选用 (/njsjc/njsjcxy.do)
/// 6) 征订教材选用 (/njsjc/njcxy.do)
/// 7) 项目申报管理 (/xmjl/xmsbsq_list)
/// 8) 项目奖励申请 (/xmjl/xmjlsq_list)
/// 9) 实习基地申请 (/sxsxgl/sxjdcxjs.do -> /jsxsd/sxsxgl/sxjd.do)

enum QualityResourcesMode: Hashable {
    case evaluationTasks
    case evaluationResults
    case workloadQuery
    case textbookCatalog
    case teacherTextbook
    case orderTextbook
    case projectDeclare
    case projectAward
    case internshipBase
}

struct QualityAndResourcesView: View {
    let mode: QualityResourcesMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .evaluationTasks:
            PaginatedApplicationListView(
                title: "教师教学评价",
                subtitle: "查看当前学年学期教学质量评价批次与开放时间",
                icon: "star.leadinghalf.filled",
                tint: .green,
                entryPath: "/jspj/jspj_find.do",
                readOnlyNotice: "安全保护：教学评价填报提交已在原生端锁定为只读，如需参评请点击「切到网页模式操作」。",
                onOpenWeb: onOpenWeb
            )
        case .evaluationResults:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "评价结果查询",
                    subtitle: "按学期查看课程类别汇总得分与分课程学生评教明细",
                    icon: "chart.pie",
                    tint: .green,
                    entryPath: "/jspj/pjjg_list.do",
                    queryPath: "/jsxsd/jspj/pjjg_list.do",
                    autoQueryOnLoad: true,
                    supportsMultiTable: true
                ),
                onOpenWeb: onOpenWeb
            )
        case .workloadQuery:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "工作量查询",
                    subtitle: "按学年学期级联选择计算范围，统计教学工作量",
                    icon: "hourglass",
                    tint: .green,
                    entryPath: "/jxgzl/jsgzl_find",
                    queryPath: "/jsxsd/jxgzl/jsgzl_list",
                    cascadeFields: ["xnxq01id"],
                    requiredFields: ["xnxq01id": "学年学期", "jsfwdm": "计算范围"],
                    autoQueryOnLoad: false,
                    extraPreviewLabel: "非教学工作量申报预览",
                    extraPreviewPathBuilder: { payload in
                        let sem = payload["xnxq01id"] ?? ""
                        let scope = payload["jsfwdm"] ?? ""
                        guard !sem.isEmpty, !scope.isEmpty else { return nil }
                        return "/jsxsd/jxgzl/jsgzl_fjxgzlSb?jsfwdm=\(scope)&xnxqh=\(sem)"
                    }
                ),
                onOpenWeb: onOpenWeb
            )
        case .textbookCatalog:
            PaginatedApplicationListView(
                title: "教材书目增加",
                subtitle: "查看已申报教材 ISBN、版次、出版社与审核状态",
                icon: "text.badge.plus",
                tint: .green,
                entryPath: "/view/njcgl/jcsm_sq.jsp",
                readOnlyNotice: "安全保护：教材书目新增、编辑与批量送审已锁定为只读预览，不发送写请求。",
                extraPreviewTitle: "新增书目表单预览",
                extraPreviewPath: "/jsxsd/view/njcgl/zyxxgl_jcsm_add.jsp?xnxq=",
                onOpenWeb: onOpenWeb
            )
        case .teacherTextbook:
            PaginatedApplicationListView(
                title: "教师教材选用",
                subtitle: "查看所授课程教材选用清单、订价与订购册数",
                icon: "book",
                tint: .green,
                entryPath: "/njsjc/njsjcxy.do",
                readOnlyNotice: "安全保护：新增与修改教师选用教材操作已锁定为只读预览。",
                extraPreviewTitle: "新增教材选用预览",
                extraPreviewPath: "/jsxsd/view/njcgl/njcxy_zj.jsp?xnxq01id=",
                onOpenWeb: onOpenWeb
            )
        case .orderTextbook:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "征订教材选用",
                    subtitle: "按班级与课程检索教学班级征订教材及审核状态",
                    icon: "cart",
                    tint: .green,
                    entryPath: "/njsjc/njcxy.do",
                    queryPath: "/jsxsd/njsjc/njcxy.do",
                    autoQueryOnLoad: true,
                    readOnlyNotice: "安全保护：批量更改征订数量、清空或送审已锁定为只读，支持条件筛选查询。"
                ),
                onOpenWeb: onOpenWeb
            )
        case .projectDeclare:
            PaginatedApplicationListView(
                title: "项目申报管理",
                subtitle: "管理教学成果与教改项目申报记录、附件与审核进度",
                icon: "doc.badge.plus",
                tint: .green,
                entryPath: "/xmjl/xmsbsq_list",
                readOnlyNotice: "安全保护：新增、修改与项目送审已锁定为只读预览，点击右侧「新申报预览」可查看表单结构。",
                extraPreviewTitle: "新项目申报预览",
                extraPreviewPath: "/jsxsd/view/project/jxcggl/xmsbsq_edit.jsp?id=",
                onOpenWeb: onOpenWeb
            )
        case .projectAward:
            PaginatedApplicationListView(
                title: "项目奖励申请",
                subtitle: "查看教学成果奖励申报记录、参与人员与佐证预览",
                icon: "rosette",
                tint: .green,
                entryPath: "/xmjl/xmjlsq_list",
                readOnlyNotice: "安全保护：奖励申请填报、修改与送审已在原生端锁定为只读预览。",
                extraPreviewTitle: "新奖励申请预览",
                extraPreviewPath: "/jsxsd/view/project/jxcggl/xmjlsq_edit.jsp?id=",
                onOpenWeb: onOpenWeb
            )
        case .internshipBase:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "实习基地申请",
                    subtitle: "按基地类别、名称、单位及建成时间多条件检索实习实训基地",
                    icon: "briefcase",
                    tint: .green,
                    entryPath: "/sxsxgl/sxjdcxjs.do",
                    queryPath: "/jsxsd/sxsxgl/sxjd.do",
                    autoQueryOnLoad: true,
                    readOnlyNotice: "安全保护：查询为真实只读请求；如需新增基地申报或修改，请切网页模式操作。"
                ),
                onOpenWeb: onOpenWeb
            )
        }
    }
}
