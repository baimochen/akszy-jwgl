import Foundation
import LocalAuthentication

/// 用触控 ID 或开机密码解锁已保存的账号。
enum Biometrics {
    static func available() -> Bool {
        let ctx = LAContext()
        return ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    static func authorize(_ reason: String) async -> Bool {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = "用开机密码"
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            // 仅当设备确实未设置开机密码时才允许放行，策略锁定/错误一律 Fail-Closed
            if let laErr = err as? LAError, laErr.code == .passcodeNotSet {
                return true
            }
            return false
        }
        return await withCheckedContinuation { cont in
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
                cont.resume(returning: ok)
            }
        }
    }
}
