import SwiftUI

/// 毕业设计全流程专属原生套件（覆盖全部 11 项 /bysj/ 模块）：
/// 1)  课题申报管理 (/bysj/jskt.do)
/// 2)  学生选题处理 (/view/bysj/xsxt_find.jsp -> /jsxsd/bysj/xsxtcl.do)
/// 3)  任务书填报   (/view/bysj/rws_find.jsp -> /jsxsd/bysj/findrws.do)
/// 4)  开题报告查看 (/view/bysj/ktbg_find.jsp -> /jsxsd/bysj/findktbg.do)
/// 5)  过程指导情况 (/view/bysj/sjzd_find.jsp -> /jsxsd/bysj/toFindGczd.do)
/// 6)  中期报告填报 (/view/bysj/zqbg_find.jsp -> /jsxsd/bysj/fingzqbg.do)
/// 7)  明评论文审核 (/view/bysj/sjpy_find.jsp -> /jsxsd/bysj/toFindBysj.do)
/// 8)  盲评论文审核 (/view/bysj/sjmpzd_find.jsp -> /jsxsd/bysj/toFindBysjmpzd.do)
/// 9)  明评论文评阅 (/view/bysj/gkpy_query.jsp -> /jsxsd/bysj/toFindBysjpy.do)
/// 10) 盲评论文评阅 (/view/bysj/mppy_query.jsp -> /jsxsd/bysj/toFindBysjmp.do)
/// 11) 成绩录入     (/view/bysj/bysjcjlr_find.jsp -> /jsxsd/bysj/toFindCjlr.do)

enum GraduationMode: Hashable {
    case topics
    case studentSelection
    case taskBook
    case openingReport
    case guidanceProcess
    case midtermReport
    case openReviewAudit
    case blindReviewAudit
    case openPaperEvaluate
    case blindPaperEvaluate
    case thesisGradeEntry

    var querySpec: DomainQuerySpec? {
        switch self {
        case .topics:
            return nil
        case .studentSelection:
            return DomainQuerySpec(
                title: "学生选题处理",
                subtitle: "按届别、院系、来源与题目类别筛选学生毕业设计选题",
                icon: "person.2.circle",
                tint: .purple,
                entryPath: "/view/bysj/xsxt_find.jsp",
                queryPath: "/jsxsd/bysj/xsxtcl.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：确认/驳回学生选题操作已锁定为只读预览，支持按届别实时查询。"
            )
        case .taskBook:
            return DomainQuerySpec(
                title: "任务书填报",
                subtitle: "查询本人指导课题任务书下达情况",
                icon: "doc.text",
                tint: .purple,
                entryPath: "/view/bysj/rws_find.jsp",
                queryPath: "/jsxsd/bysj/findrws.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：任务书保存与下发在原生端锁定为只读预览，请确认后切网页提交。"
            )
        case .openingReport:
            return DomainQuerySpec(
                title: "开题报告查看",
                subtitle: "查询并审阅指导学生的开题报告列表",
                icon: "doc.richtext",
                tint: .purple,
                entryPath: "/view/bysj/ktbg_find.jsp",
                queryPath: "/jsxsd/bysj/findktbg.do",
                autoQueryOnLoad: true
            )
        case .guidanceProcess:
            return DomainQuerySpec(
                title: "过程指导情况",
                subtitle: "查看毕业设计过程指导提问与记录状态",
                icon: "person.2",
                tint: .purple,
                entryPath: "/view/bysj/sjzd_find.jsp",
                queryPath: "/jsxsd/bysj/toFindGczd.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：新增过程指导评语或提问已锁定为只读预览。"
            )
        case .midtermReport:
            return DomainQuerySpec(
                title: "中期报告填报",
                subtitle: "按届别、课题名称与学生姓名查询中期检查情况",
                icon: "flag",
                tint: .purple,
                entryPath: "/view/bysj/zqbg_find.jsp",
                queryPath: "/jsxsd/bysj/fingzqbg.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：中期检查填报保存操作已在原生端锁定为只读预览。"
            )
        case .openReviewAudit:
            return DomainQuerySpec(
                title: "明评论文审核",
                subtitle: "查询指导学生明评论文初稿提交与指导教师审核状态",
                icon: "eye.circle",
                tint: .purple,
                entryPath: "/view/bysj/sjpy_find.jsp",
                queryPath: "/jsxsd/bysj/toFindBysj.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：明评论文审核意见提交已锁定为只读预览。"
            )
        case .blindReviewAudit:
            return DomainQuerySpec(
                title: "盲评论文审核",
                subtitle: "查询盲评论文指导教师审核列表与状态",
                icon: "eye.slash.circle",
                tint: .purple,
                entryPath: "/view/bysj/sjmpzd_find.jsp",
                queryPath: "/jsxsd/bysj/toFindBysjmpzd.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：盲评审核意见提交已锁定为只读预览。"
            )
        case .openPaperEvaluate:
            return DomainQuerySpec(
                title: "明评论文评阅",
                subtitle: "查询待评阅的公开评阅论文清单",
                icon: "eye.circle",
                tint: .purple,
                entryPath: "/view/bysj/gkpy_query.jsp",
                queryPath: "/jsxsd/bysj/toFindBysjpy.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：论文评分与评阅结论提交已在原生端锁定为只读预览。"
            )
        case .blindPaperEvaluate:
            return DomainQuerySpec(
                title: "盲评论文评阅",
                subtitle: "查询分配至本人的盲评毕业论文清单",
                icon: "eye.slash.circle",
                tint: .purple,
                entryPath: "/view/bysj/mppy_query.jsp",
                queryPath: "/jsxsd/bysj/toFindBysjmp.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：盲评论文评分与提交操作已在原生端锁定为只读预览。"
            )
        case .thesisGradeEntry:
            return DomainQuerySpec(
                title: "毕业设计成绩录入",
                subtitle: "按届别查询指导/答辩学生毕业设计成绩清单",
                icon: "graduationcap",
                tint: .purple,
                entryPath: "/view/bysj/bysjcjlr_find.jsp",
                queryPath: "/jsxsd/bysj/toFindCjlr.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：毕业设计最终成绩保存与送审已锁定为只读预览，不发起真实写入。"
            )
        }
    }
}

struct GraduationView: View {
    let mode: GraduationMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        if let spec = mode.querySpec {
            DomainQueryView(spec: spec, onOpenWeb: onOpenWeb)
        } else {
            PaginatedApplicationListView(
                title: "课题申报管理",
                subtitle: "管理毕业设计申报题目、第二指导老师与审核状态",
                icon: "lightbulb",
                tint: .purple,
                entryPath: "/bysj/jskt.do",
                readOnlyNotice: "安全保护：新课题申报、修改与送审在原生端锁定为只读预览；可点击右上方预览表单结构。",
                extraPreviewTitle: "新课题申报预览",
                extraPreviewPath: "/jsxsd/view/bysj/kt_Mx.jsp?id=",
                onOpenWeb: onOpenWeb
            )
        }
    }
}
