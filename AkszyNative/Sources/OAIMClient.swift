@preconcurrency import AVFoundation
import CommonCrypto
import Foundation
import SwiftUI
import UserNotifications
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - Apple 系统本地消息通知（macOS / iOS 通用；离线时受限于官方 APNs 服务端证书限制）

final class OANotificationHelper: NSObject, UNUserNotificationCenterDelegate {
    static let shared = OANotificationHelper()
    private static var configured = false

    private static var isAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static func configure() {
        guard isAppBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = shared
        guard !configured else { return }
        configured = true
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func postIncomingNotification(title: String, body: String, peerId: String, badge: Int) {
        updateBadge(count: badge)
        let safeTitle = title.isEmpty ? "OA 新消息" : title
        #if os(macOS)
        DispatchQueue.main.async {
            if isAppBundle && !NSApplication.shared.isActive {
                NSApplication.shared.requestUserAttention(.informationalRequest)
            }
        }
        #endif
        guard isAppBundle else { return }
        configure()

        let center = UNUserNotificationCenter.current()
        center.delegate = shared
        center.getNotificationSettings { settings in
            let deliver: () -> Void = {
                let content = UNMutableNotificationContent()
                content.title = safeTitle
                content.body = body
                content.sound = .default
                content.userInfo = ["peerId": peerId]
                let req = UNNotificationRequest(
                    identifier: "oa-im-\(peerId)-\(UUID().uuidString.prefix(8))",
                    content: content,
                    trigger: nil
                )
                center.add(req) { err in
                    #if os(macOS)
                    if err != nil {
                        postMacFallbackNotification(title: safeTitle, body: body)
                    }
                    #else
                    _ = err
                    #endif
                }
            }

            switch settings.authorizationStatus {
            case .authorized, .provisional:
                deliver()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
                    if ok {
                        deliver()
                    } else {
                        #if os(macOS)
                        postMacFallbackNotification(title: safeTitle, body: body)
                        #endif
                    }
                }
            default:
                #if os(macOS)
                postMacFallbackNotification(title: safeTitle, body: body)
                #endif
            }
        }
    }

    #if os(macOS)
    private static func postMacFallbackNotification(title: String, body: String) {
        DispatchQueue.main.async {
            if let cls = NSClassFromString("NSUserNotification") as? NSObject.Type,
               let centerCls = NSClassFromString("NSUserNotificationCenter") as? NSObject.Type {
                let note = cls.init()
                note.setValue(title, forKey: "title")
                note.setValue(body, forKey: "informativeText")
                note.setValue("NSUserNotificationDefaultSoundName", forKey: "soundName")
                let sel = NSSelectorFromString("defaultUserNotificationCenter")
                if centerCls.responds(to: sel),
                   let defCenter = centerCls.perform(sel)?.takeUnretainedValue() as? NSObject {
                    let deliverSel = NSSelectorFromString("deliverNotification:")
                    if defCenter.responds(to: deliverSel) {
                        _ = defCenter.perform(deliverSel, with: note)
                        return
                    }
                }
            }
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
    }
    #endif

    static func updateBadge(count: Int) {
        let safe = max(0, count)
        #if os(macOS)
        DispatchQueue.main.async {
            if isAppBundle {
                NSApplication.shared.dockTile.badgeLabel = safe > 0 ? "\(safe)" : nil
            }
        }
        #else
        if isAppBundle {
            if #available(iOS 16.0, *) {
                UNUserNotificationCenter.current().setBadgeCount(safe) { _ in }
            }
        }
        #endif
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge, .list])
    }
}

// MARK: - E-Mobile 7 / Openfire 即时消息模型

struct OAChatConversation: Identifiable, Hashable {
    let id: String              // 对端 userId 或群组 groupId
    let targetId: String        // 原始会话 key（如 "4518,42863"）
    let targetType: Int         // 0=单聊, 1=群聊
    var title: String
    var lastContent: String
    var lastTimeMs: Int64
    var lastSendId: String
    var lastMsgId: String
    var unreadCount: Int
    var avatarPath: String = ""
    var position: String = ""
    var workStatus: String = ""

    var isGroup: Bool { targetType == 1 }

    var shortTitle: String {
        let s = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.count >= 2 ? String(s.suffix(2)) : (s.isEmpty ? "聊" : s)
    }

    var formattedTime: String {
        guard lastTimeMs > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(lastTimeMs) / 1000.0)
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = cal.isDateInToday(date) ? "HH:mm" : "M/d"
        return fmt.string(from: date)
    }
}

struct OAChatMessage: Identifiable, Hashable {
    let id: String
    let fromUserId: String
    let targetId: String
    let objectName: String
    let content: String
    let sendTimeMs: Int64
    var read: Bool
    var peerHasRead: Bool = false
    var isSending: Bool = false
    var sendError: String? = nil

    // 媒体 / 文件 / 语音 / 抖一抖 / 引用 / 撤回扩展元数据
    var imgUri: String = ""
    var thumbnailId: String = ""
    var imageBase64: String = ""
    var voiceBase64: String = ""
    var voiceDuration: Int = 0
    var fileId: String = ""
    var fileName: String = ""
    var fileSize: Int64 = 0
    var fileType: String = ""
    var videoDuration: Int = 0
    var pushType: String = ""
    var localFilePath: String = ""
    var replyMsgId: String = ""
    var notiType: String = ""
    var withdrawId: String = ""
    var withdrawUserId: String = ""
    var withdrawFromUserId: String = ""

    var isImageMessage: Bool { objectName == "RC:ImgMsg" }
    var isVoiceMessage: Bool { objectName == "RC:VcMsg" }
    var isAttachmentMessage: Bool { objectName == "FW:attachmentMsg" }
    var isShakeMessage: Bool {
        (objectName == "FW:CustomMsg" && pushType == "weaver_shakeMsg") || objectName == "weaver_shakeMsg"
    }
    var isNoShakeHint: Bool { objectName == "no-shake" }
    var isWithdrawMessage: Bool {
        objectName == ":withdraw:"
            || objectName.contains(":withdraw:")
            || objectName.lowercased() == "withdraw"
            || (objectName == "RC:InfoNtf" && notiType == "noti_withdraw")
    }
    var isDeletedMessage: Bool { objectName == ":deleted:" }
    var isSystemBannerMessage: Bool {
        isShakeMessage || isNoShakeHint || isWithdrawMessage || isDeletedMessage
    }

    var resolvedFileName: String {
        if !fileName.isEmpty { return fileName }
        let cleaned = content.replacingOccurrences(of: "[文件] ", with: "")
        return cleaned.isEmpty || cleaned == "[文件]" ? "未知文件" : cleaned
    }

    var resolvedFileExt: String {
        let extFromType = fileType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !extFromType.isEmpty, extFromType != "application/octet-stream", !extFromType.contains("/") {
            return extFromType
        }
        let fromName = (resolvedFileName as NSString).pathExtension.lowercased()
        if !fromName.isEmpty { return fromName }
        if extFromType.contains("/") {
            return extFromType.split(separator: "/").last.map(String.init) ?? ""
        }
        return ""
    }

    var isVideoAttachment: Bool {
        isAttachmentMessage && Self.videoExtensions.contains(resolvedFileExt)
    }

    var formattedFileSize: String {
        guard fileSize > 0 else { return "" }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    private static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "webm", "3gp", "avi", "mkv"]

    var formattedTime: String {
        guard sendTimeMs > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(sendTimeMs) / 1000.0)
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = cal.isDateInToday(date) ? "HH:mm" : "M/d HH:mm"
        return fmt.string(from: date)
    }
}

/// 同事在线状态（对齐 E-Mobile `<presence>` / `statuswithoutsub`）
enum OAOnlineState: String, Hashable {
    case offline
    case pc
    case mobile
    case both

    var isOnline: Bool { self != .offline }

    var badgeText: String {
        switch self {
        case .pc: return "电脑在线"
        case .mobile: return "手机在线"
        case .both: return "电脑+手机在线"
        case .offline: return "离线"
        }
    }

    var shortLabel: String {
        switch self {
        case .pc: return "电脑"
        case .mobile: return "手机"
        case .both: return "双端"
        case .offline: return ""
        }
    }

    static func fromStatusToken(_ raw: String) -> OAOnlineState {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "pc", "web", "1": return .pc
        case "mobile", "ios", "android": return .mobile
        case "all", "2", "both": return .both
        default: return .offline
        }
    }
}

struct OAWorkCondPreset: Identifiable, Hashable {
    let id: String
    let text: String
    let icon: String
}

struct OAEmpUserDetail: Equatable {
    var userId: String = ""
    var name: String = ""
    var workCode: String = ""
    var department: String = ""
    var position: String = ""
    var gender: Int = 1 // 1=男, 2=女
    var mobile: String = ""
    var telephone: String = ""
    var otherphone: String = ""
    var email: String = ""
    var nickName: String = ""
    var avatarMediaId: String = ""
    var avatarShowName: String = ""
    var avatarShowColor: String = "#55B1F9"
    var workCondText: String = ""
    var workCondIcon: String = ""
    var tenantName: String = ""
}

/// 跨平台语音录制器（8kHz 16-bit 单声道 PCM 录制后编码为标准 #!AMR\n，同时支持 #!AMR\n -> WAV 解码以实现 iOS/macOS 全平台稳定播放）
@MainActor
final class OAVoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    static let liveBarCount = 96

    @Published var isRecording = false
    @Published var elapsedSeconds: Int = 0
    @Published var lastError: String? = nil
    @Published var meterLevels: [CGFloat] = Array(repeating: 0.06, count: 96)

    private var recorder: AVAudioRecorder?
    private var rawPCMURL: URL?
    private var timer: Timer?
    private var startedAt: Date?
    private var isStarting = false
    private var pendingFinishMode: Bool? = nil // nil=none, false=send, true=cancel
    private var onDeferredFinish: ((URL, Int, [CGFloat]) -> Void)?
    private var rawRecordedLevels: [CGFloat] = []

    deinit {
        timer?.invalidate()
        recorder?.stop()
    }

    /// 当前是否已同步具备麦克风权限（已授权时避免挂起等待，确保按住即刻响应）
    static var hasImmediatePermission: Bool {
        #if os(iOS)
        if #available(iOS 17.0, *) {
            return AVAudioApplication.shared.recordPermission == .granted
        } else {
            return AVAudioSession.sharedInstance().recordPermission == .granted
        }
        #else
        return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        #endif
    }

    func requestPermissionIfNeeded() async -> Bool {
        if Self.hasImmediatePermission { return true }
        return await withCheckedContinuation { cont in
            #if os(iOS)
            if #available(iOS 17.0, *) {
                AVAudioApplication.requestRecordPermission { ok in cont.resume(returning: ok) }
            } else {
                AVAudioSession.sharedInstance().requestRecordPermission { ok in cont.resume(returning: ok) }
            }
            #else
            AVCaptureDevice.requestAccess(for: .audio) { ok in cont.resume(returning: ok) }
            #endif
        }
    }

    @discardableResult
    func startRecording(onDeferredFinish: ((URL, Int, [CGFloat]) -> Void)? = nil) async -> Bool {
        guard !isRecording && !isStarting else { return true }
        lastError = nil
        pendingFinishMode = nil
        self.onDeferredFinish = onDeferredFinish
        isStarting = true

        if !Self.hasImmediatePermission {
            let granted = await requestPermissionIfNeeded()
            guard granted else {
                isStarting = false
                pendingFinishMode = nil
                self.onDeferredFinish = nil
                lastError = "未授予麦克风权限，请在系统设置中允许访问麦克风"
                return false
            }
        }

        if let cancelled = pendingFinishMode {
            isStarting = false
            pendingFinishMode = nil
            self.onDeferredFinish = nil
            return !cancelled
        }

        #if os(iOS)
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try audioSession.setActive(true)
        } catch {
            isStarting = false
            pendingFinishMode = nil
            self.onDeferredFinish = nil
            lastError = "音频会话初始化失败：\(error.localizedDescription)"
            return false
        }
        #endif

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OAVoiceOut", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(UUID().uuidString.lowercased()).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 8000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        do {
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.delegate = self
            rec.isMeteringEnabled = true
            guard rec.prepareToRecord(), rec.record() else {
                isStarting = false
                pendingFinishMode = nil
                self.onDeferredFinish = nil
                lastError = "无法启动麦克风录音"
                return false
            }
            recorder = rec
            rawPCMURL = url
            startedAt = Date()
            elapsedSeconds = 0
            rawRecordedLevels = []
            meterLevels = Array(repeating: 0.06, count: Self.liveBarCount)
            isRecording = true
            isStarting = false

            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.045, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let startedAt = self.startedAt, self.isRecording else { return }
                    self.elapsedSeconds = max(0, Int(Date().timeIntervalSince(startedAt)))
                    if let r = self.recorder {
                        r.updateMeters()
                        let power = r.averagePower(forChannel: 0) // -160...0
                        // 安静时保持接近底线圆点（0.06），说话时灵敏跃升至 1.0
                        let linear = max(0.0, min(1.0, (power + 48.0) / 42.0))
                        let curved = pow(linear, 1.35)
                        let norm = CGFloat(max(0.06, min(1.0, curved)))
                        self.rawRecordedLevels.append(norm)
                        var next = self.meterLevels
                        if !next.isEmpty { next.removeFirst() }
                        next.append(norm)
                        self.meterLevels = next
                    }
                }
            }

            if let pendingCancel = pendingFinishMode {
                pendingFinishMode = nil
                let deferredCb = self.onDeferredFinish
                self.onDeferredFinish = nil
                if pendingCancel {
                    _ = stopRecording(cancel: true)
                } else {
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: 220_000_000)
                        guard let self else { return }
                        if let res = self.stopRecording(cancel: false) {
                            deferredCb?(res.url, res.duration, res.bars)
                        }
                    }
                }
            }
            return true
        } catch {
            isStarting = false
            pendingFinishMode = nil
            self.onDeferredFinish = nil
            lastError = "录音初始化失败：\(error.localizedDescription)"
            return false
        }
    }

    func stopRecording(cancel: Bool = false) -> (url: URL, duration: Int, bars: [CGFloat])? {
        if isStarting && !isRecording {
            pendingFinishMode = cancel
            return nil
        }
        timer?.invalidate()
        timer = nil
        onDeferredFinish = nil
        let dur = max(1, Int(round(Date().timeIntervalSince(startedAt ?? Date()))))
        let captured = Self.resampleBars(rawRecordedLevels, targetCount: 64)
        recorder?.stop()
        recorder = nil
        isRecording = false
        elapsedSeconds = 0
        startedAt = nil
        rawRecordedLevels = []
        meterLevels = Array(repeating: 0.06, count: Self.liveBarCount)
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        guard let wavURL = rawPCMURL else { return nil }
        rawPCMURL = nil
        if cancel {
            try? FileManager.default.removeItem(at: wavURL)
            return nil
        }
        defer { try? FileManager.default.removeItem(at: wavURL) }
        guard let amrURL = Self.encodeWAVToAMR(wavURL: wavURL) else {
            lastError = "语音编码为 AMR 失败"
            return nil
        }
        return (amrURL, dur, captured)
    }

    nonisolated static func resampleBars(_ samples: [CGFloat], targetCount: Int = 36) -> [CGFloat] {
        guard targetCount > 0 else { return [] }
        guard !samples.isEmpty else {
            return Array(repeating: 0.08, count: targetCount)
        }
        var out: [CGFloat] = []
        out.reserveCapacity(targetCount)
        let n = samples.count
        for i in 0..<targetCount {
            let start = (i * n) / targetCount
            let end = max(start + 1, ((i + 1) * n) / targetCount)
            var peak: CGFloat = 0.06
            for j in start..<min(n, end) {
                if samples[j] > peak { peak = samples[j] }
            }
            out.append(peak)
        }
        return out
    }

    nonisolated static func computeWaveformBars(fromWAVData wav: Data, targetCount: Int = 34) -> [CGFloat] {
        guard wav.count > 44, targetCount > 0 else {
            return Array(repeating: 0.14, count: max(1, targetCount))
        }
        let pcmBytes = wav.count - 44
        let sampleCount = pcmBytes / 2
        guard sampleCount > 0 else { return Array(repeating: 0.14, count: targetCount) }
        var peaks = [CGFloat](repeating: 0.06, count: targetCount)
        wav.withUnsafeBytes { raw in
            guard let base = raw.baseAddress?.advanced(by: 44).assumingMemoryBound(to: Int16.self) else { return }
            var globalMax: Int32 = 1
            var bucketMax = [Int32](repeating: 0, count: targetCount)
            for i in 0..<targetCount {
                let s = (i * sampleCount) / targetCount
                let e = max(s + 1, ((i + 1) * sampleCount) / targetCount)
                let step = max(1, (e - s) / 32)
                var m: Int32 = 0
                var j = s
                while j < min(sampleCount, e) {
                    let v = abs(Int32(base[j]))
                    if v > m { m = v }
                    j += step
                }
                bucketMax[i] = m
                if m > globalMax { globalMax = m }
            }
            let denom = max(Double(globalMax), 1800.0)
            for i in 0..<targetCount {
                let ratio = Double(bucketMax[i]) / denom
                peaks[i] = CGFloat(max(0.06, min(1.0, pow(ratio, 0.85))))
            }
        }
        return peaks
    }

    /// 将标准 #!AMR\n 语音数据解码为 8kHz 16-bit 单声道 WAV（保证 iOS / macOS 的 AVAudioPlayer 100% 可播放）
    nonisolated static func decodeAMRToWAVData(_ amrData: Data) -> Data? {
        guard amrData.count > 6, amrData.starts(with: Data("#!AMR\n".utf8)) else { return nil }
        var pcmPtr: UnsafeMutablePointer<Int16>? = nil
        var sampleCount: Int = 0
        let rc = amrData.withUnsafeBytes { rawBuf -> Int32 in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return akszy_decode_amrnb_alloc(base, amrData.count, &pcmPtr, &sampleCount)
        }
        guard rc == 0, let ptr = pcmPtr, sampleCount > 0 else {
            if let pcmPtr { akszy_free_buffer(pcmPtr) }
            return nil
        }
        defer { akszy_free_buffer(ptr) }

        let pcmByteCount = UInt32(sampleCount * MemoryLayout<Int16>.size)
        let chunkSize = UInt32(36) + pcmByteCount
        var wav = Data(capacity: 44 + Int(pcmByteCount))
        wav.append(Data("RIFF".utf8))
        var leChunk = chunkSize.littleEndian
        wav.append(Data(bytes: &leChunk, count: 4))
        wav.append(Data("WAVE".utf8))
        wav.append(Data("fmt ".utf8))
        var fmtLen = UInt32(16).littleEndian
        wav.append(Data(bytes: &fmtLen, count: 4))
        var audioFmt = UInt16(1).littleEndian // PCM
        wav.append(Data(bytes: &audioFmt, count: 2))
        var channels = UInt16(1).littleEndian
        wav.append(Data(bytes: &channels, count: 2))
        var sampleRate = UInt32(8000).littleEndian
        wav.append(Data(bytes: &sampleRate, count: 4))
        var byteRate = UInt32(16000).littleEndian
        wav.append(Data(bytes: &byteRate, count: 4))
        var blockAlign = UInt16(2).littleEndian
        wav.append(Data(bytes: &blockAlign, count: 2))
        var bitsPerSample = UInt16(16).littleEndian
        wav.append(Data(bytes: &bitsPerSample, count: 2))
        wav.append(Data("data".utf8))
        var leDataLen = pcmByteCount.littleEndian
        wav.append(Data(bytes: &leDataLen, count: 4))
        wav.append(UnsafeBufferPointer(start: ptr, count: sampleCount))
        return wav
    }

    private static func encodeWAVToAMR(wavURL: URL) -> URL? {
        guard let file = try? AVAudioFile(forReading: wavURL) else { return nil }
        let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 8000, channels: 1, interleaved: true)!
        let frameCount = AVAudioFrameCount(max(1, file.length))
        guard let srcBuffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount) else { return nil }
        do {
            try file.read(into: srcBuffer)
        } catch {
            return nil
        }
        let pcmSamples: [Int16]
        if file.processingFormat.sampleRate == 8000 && file.processingFormat.channelCount == 1 && file.processingFormat.commonFormat == .pcmFormatInt16,
           let ch = srcBuffer.int16ChannelData {
            pcmSamples = Array(UnsafeBufferPointer(start: ch[0], count: Int(srcBuffer.frameLength)))
        } else if let converter = AVAudioConverter(from: file.processingFormat, to: targetFormat) {
            let ratio = 8000.0 / file.processingFormat.sampleRate
            let outCap = AVAudioFrameCount(max(160, Double(srcBuffer.frameLength) * ratio + 160))
            guard let outBuf = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCap) else { return nil }
            var supplied = false
            var convErr: NSError?
            let status = converter.convert(to: outBuf, error: &convErr) { _, outStatus in
                if supplied {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                outStatus.pointee = .haveData
                return srcBuffer
            }
            guard status != .error, let ch = outBuf.int16ChannelData, outBuf.frameLength > 0 else { return nil }
            pcmSamples = Array(UnsafeBufferPointer(start: ch[0], count: Int(outBuf.frameLength)))
        } else {
            return nil
        }
        guard !pcmSamples.isEmpty else { return nil }
        let cap = 6 + ((pcmSamples.count / 160) + 2) * 32
        var outBytes = [UInt8](repeating: 0, count: cap)
        let written = pcmSamples.withUnsafeBufferPointer { ptr -> Int32 in
            guard let base = ptr.baseAddress else { return -1 }
            return akszy_encode_amrnb(base, pcmSamples.count, &outBytes, cap)
        }
        guard written > 6 else { return nil }
        let amrURL = wavURL.deletingPathExtension().appendingPathExtension("amr")
        do {
            try Data(outBytes.prefix(Int(written))).write(to: amrURL)
            return amrURL
        } catch {
            return nil
        }
    }
}

struct OAEmpIMSession: Codable {
    let empBaseURL: URL
    let accessToken: String
    let userId: String
    let userName: String
    let udid: String
    let msgToken: String
    let msgDomain: String
    let wsHost: String
    let wsPort: String
    let wsEncrypt: Bool
    let revokeLimitSec: Int?

    static var clientResource: String {
        #if os(macOS)
        return "pc"
        #else
        return "mobile"
        #endif
    }

    static var presenceDevice: String {
        #if os(macOS)
        return "pc"
        #else
        return "mobile"
        #endif
    }

    var xmppNode: String {
        "\(userId)|\(udid.lowercased())"
    }

    var fullJID: String {
        "\(xmppNode)@\(msgDomain)/\(Self.clientResource)"
    }

    var wsURL: URL? {
        let scheme = wsEncrypt ? "wss" : "ws"
        return URL(string: "\(scheme)://\(wsHost):\(wsPort)/ws/")
    }
}

// MARK: - XML Stanza 轻量解析

private final class OAXMLNode {
    let name: String
    var attributes: [String: String]
    var text: String = ""
    var children: [OAXMLNode] = []

    init(name: String, attributes: [String: String] = [:]) {
        self.name = name
        self.attributes = attributes
    }

    func firstChild(named target: String) -> OAXMLNode? {
        if name == target || name.hasSuffix(":\(target)") { return self }
        for child in children {
            if let hit = child.firstChild(named: target) { return hit }
        }
        return nil
    }
}

private final class OAXMLStanzaParser: NSObject, XMLParserDelegate {
    private var stack: [OAXMLNode] = []
    private var root: OAXMLNode?

    static func parse(_ xml: String) -> OAXMLNode? {
        parseAll(xml).first
    }

    static func parseAll(_ xml: String) -> [OAXMLNode] {
        let cleaned = stripControlChars(xml)
        let wrapped = "<wrapper>\(cleaned)</wrapper>"
        guard let data = wrapped.data(using: .utf8) else { return [] }
        let parser = XMLParser(data: data)
        let delegate = OAXMLStanzaParser()
        parser.delegate = delegate
        guard parser.parse(), let root = delegate.root else { return [] }
        return root.children
    }

    private static func stripControlChars(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for scalar in s.unicodeScalars {
            let v = scalar.value
            if v == 0x09 || v == 0x0A || v == 0x0D || (v >= 0x20 && v != 0x7F && !(v >= 0x80 && v <= 0x9F)) {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let node = OAXMLNode(name: elementName, attributes: attributeDict)
        if root == nil { root = node }
        stack.last?.children.append(node)
        stack.append(node)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        _ = stack.popLast()
    }
}

// MARK: - EMP SSO 换票 + Openfire XMPP over WebSocket 客户端

enum OAIMError: LocalizedError {
    case missingSSO(String)
    case authFailed(String)
    case empAPIError(httpStatus: Int, errCode: Int, message: String)
    case disconnected
    case timeout

    var errorDescription: String? {
        switch self {
        case .missingSSO(let s): return s
        case .authFailed(let s): return "OA 即时通讯认证失败：\(s)"
        case .empAPIError(_, _, let msg): return msg
        case .disconnected: return "OA 即时通讯连接已断开"
        case .timeout: return "OA 即时通讯请求超时"
        }
    }
}

@MainActor
final class OAChatStore: ObservableObject {
    @Published var conversations: [OAChatConversation] = []
    @Published var messagesByPeer: [String: [OAChatMessage]] = [:]
    @Published var isConnecting = false
    @Published var isConnected = false
    @Published var isLoadingConversations = false
    @Published var loadingHistoryPeerId: String?
    @Published var errorMessage: String?
    /// 短暂自动消失的轻提示（例如「撤回失败」），不关联重连且无需手动关闭
    @Published var transientNotice: String?
    @Published var currentUserId = ""
    @Published var currentUserName = ""
    @Published var activePeerId: String? = nil
    @Published var shakeEventCount: Int = 0
    @Published var lastShakePeerId: String? = nil
    @Published var playingVoiceMsgId: String? = nil
    @Published var playingVoiceProgress: Double = 0
    @Published var playingVoiceCurrentTime: TimeInterval = 0
    @Published var playingVoiceDuration: TimeInterval = 0
    @Published var waveformBarsByMsgId: [String: [CGFloat]] = [:]
    @Published var onlineStatusByUser: [String: OAOnlineState] = [:]
    @Published var myEmpProfile: OAEmpUserDetail? = nil
    @Published var workCondPresets: [OAWorkCondPreset] = []
    @Published var withdrawingMsgIds: Set<String> = []
    /// 隐藏高级撤回开关（默认关闭；需在工作台连续点击 5 次并输入倒写工号解锁）
    @Published var secretRecallUnlocked: Bool = false
    /// 鬼畜撤回模式当前生效的单个对方 userId（全端同步：仅对该单聊对方生效，对方每发一条消息立即自动撤回）
    @Published var autoWithdrawPeerId: String? = nil
    @Published var sendReadReceipts: Bool = {
        let key = "oa_send_read_receipts"
        return UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }() {
        didSet {
            UserDefaults.standard.set(sendReadReceipts, forKey: "oa_send_read_receipts")
        }
    }

    private var notificationTokens: [NSObjectProtocol] = []

    init() {
        let t1 = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let val = UserDefaults.standard.object(forKey: "oa_send_read_receipts") as? Bool ?? true
                if self.sendReadReceipts != val {
                    self.sendReadReceipts = val
                }
            }
        }
        let t2 = NotificationCenter.default.addObserver(
            forName: .akszyAccountWillChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reset()
            }
        }
        notificationTokens = [t1, t2]
    }

    deinit {
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
        heartbeatTask?.cancel()
        receiveTask?.cancel()
        reconnectTask?.cancel()
        activeConnectTask?.cancel()
        voicePlayCheckTask?.cancel()
        transientNoticeTask?.cancel()
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsSession?.invalidateAndCancel()
    }

    var totalUnreadCount: Int {
        conversations.reduce(0) { $0 + max(0, $1.unreadCount) }
    }

    private var empSession: OAEmpIMSession?
    private var wsTask: URLSessionWebSocketTask?
    private var wsSession: URLSession?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var activeConnectTask: Task<Void, Error>?
    private var handshakeContinuation: CheckedContinuation<Void, Error>?
    private enum WithdrawServerOutcome {
        case acknowledged
        case rejected(String)
        case timeout
    }

    private var pendingIQs: [String: CheckedContinuation<OAXMLNode, Error>] = [:]
    private var pendingOutgoing: [String: (peerId: String, timeoutTask: Task<Void, Never>)] = [:]
    private var pendingWithdraws: [String: CheckedContinuation<WithdrawServerOutcome, Never>] = [:]
    private var handshakeStage: HandshakeStage = .idle
    private var reconnectAttempt = 0
    private var isManualDisconnect = false
    private var isConflictDisconnect = false
    private var pendingHeartbeatId: String?
    private var lastPongAt = Date()
    private var hasSyncedConversationsOnce = false
    private var notifiedMsgIds = Set<String>()
    private var lastShakeSentAt: [String: Date] = [:]
    private var voicePlayer: AVAudioPlayer?
    private var voicePlayCheckTask: Task<Void, Never>?
    private var transientNoticeTask: Task<Void, Never>?
    private let cachedMediaData: NSCache<NSString, NSData> = {
        let c = NSCache<NSString, NSData>()
        c.countLimit = 120
        c.totalCostLimit = 40 * 1024 * 1024
        return c
    }()
    private var inflightMediaTasks: [String: Task<URL, Error>] = [:]

    private enum HandshakeStage {
        case idle
        case waitOpen1
        case waitFeatures1
        case waitChallenge
        case waitAuthResult
        case waitOpen2
        case waitFeatures2
        case waitBind
        case waitSession
        case ready
    }

    func reset() {
        disconnect()
        conversations = []
        messagesByPeer = [:]
        errorMessage = nil
        currentUserId = ""
        currentUserName = ""
        activePeerId = nil
        hasSyncedConversationsOnce = false
        notifiedMsgIds.removeAll()
        lastShakeSentAt.removeAll()
        secretRecallUnlocked = false
        AppSafetyUnlock.shared.isUnlocked = false
        autoWithdrawPeerId = nil
        transientNoticeTask?.cancel()
        transientNoticeTask = nil
        transientNotice = nil
        stopVoicePlayback()
        myEmpProfile = nil
        workCondPresets = []
        onlineStatusByUser = [:]
        waveformBarsByMsgId.removeAll()
        cachedMediaData.removeAllObjects()
        for (_, task) in inflightMediaTasks { task.cancel() }
        inflightMediaTasks.removeAll()
        empSession = nil
        Self.clearPersistedEmpSession()
        OANotificationHelper.updateBadge(count: 0)
    }

    func disconnect() {
        isManualDisconnect = true
        isConflictDisconnect = false
        reconnectTask?.cancel()
        reconnectTask = nil
        tearDownTransport()
        isConnecting = false
    }

    private func tearDownTransport() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        pendingHeartbeatId = nil
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsTask = nil
        wsSession?.invalidateAndCancel()
        wsSession = nil
        isConnected = false
        handshakeStage = .idle
        if let hc = handshakeContinuation {
            handshakeContinuation = nil
            hc.resume(throwing: OAIMError.disconnected)
        }
        let iqs = pendingIQs
        pendingIQs.removeAll()
        for (_, cont) in iqs {
            cont.resume(throwing: OAIMError.disconnected)
        }
        let outgoing = pendingOutgoing
        pendingOutgoing.removeAll()
        for (msgId, entry) in outgoing {
            entry.timeoutTask.cancel()
            markMessageSent(peerId: entry.peerId, msgId: msgId, error: "连接已断开，未确认送达")
        }
        let inflightWithdraws = pendingWithdraws
        pendingWithdraws.removeAll()
        for (_, cont) in inflightWithdraws {
            cont.resume(returning: .rejected("连接已断开"))
        }
    }

    private static func isCancellationError(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlErr = error as? URLError, urlErr.code == .cancelled { return true }
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled
    }

    func ensureConnectedAndRefresh() async {
        isManualDisconnect = false
        isConflictDisconnect = false
        reconnectTask?.cancel()
        reconnectTask = nil
        do {
            try await connectIfNeeded()
            await refreshConversations()
        } catch {
            if !Self.isCancellationError(error) {
                errorMessage = error.localizedDescription
            }
        }
    }

    func handleAppBecameActive() async {
        guard !isManualDisconnect, !isConflictDisconnect, empSession != nil || !conversations.isEmpty else { return }
        if !isConnected || wsTask == nil {
            await ensureConnectedAndRefresh()
        } else {
            let hbId = "hb_\(UUID().uuidString.prefix(8))"
            pendingHeartbeatId = hbId
            let ping = "<iq id='\(hbId)' xmlns='jabber:client' type='get'><ping xmlns='urn:xmpp:ping'/></iq>"
            do {
                try await wsTask?.send(.string(ping))
            } catch {
                handleTransportFailure(error)
            }
        }
    }

    func connectIfNeeded() async throws {
        if isConnected, wsTask != nil { return }
        if let existing = activeConnectTask {
            return try await existing.value
        }
        let task = Task<Void, Error> {
            self.isConnecting = true
            self.errorMessage = nil
            defer { self.isConnecting = false }

            if let cached = self.empSession ?? Self.loadPersistedEmpSession() {
                do {
                    self.empSession = cached
                    self.currentUserId = cached.userId
                    self.currentUserName = cached.userName
                    try await self.openWebSocketAndAuthenticate(session: cached)
                    self.isConnected = true
                    self.isConflictDisconnect = false
                    self.reconnectAttempt = 0
                    self.lastPongAt = Date()
                    self.startHeartbeat()
                    return
                } catch {
                    // 缓存令牌过期或失效时静默清掉并回退完整换票
                    Self.clearPersistedEmpSession()
                    self.empSession = nil
                }
            }

            let session = try await self.authenticateEMPAndGetIMToken()
            self.empSession = session
            Self.savePersistedEmpSession(session)
            self.currentUserId = session.userId
            self.currentUserName = session.userName

            try await self.openWebSocketAndAuthenticate(session: session)
            self.isConnected = true
            self.isConflictDisconnect = false
            self.reconnectAttempt = 0
            self.lastPongAt = Date()
            self.startHeartbeat()
        }
        activeConnectTask = task
        defer { activeConnectTask = nil }
        try await task.value
    }

    func refreshConversations() async {
        isLoadingConversations = true
        defer { isLoadingConversations = false }
        do {
            try await connectIfNeeded()
            let iq: OAXMLNode
            do {
                iq = try await sendIQ(xmlns: "http://weaver.com.cn/getConversation", type: "get", jsonBody: "{}")
            } catch {
                if Self.isCancellationError(error) { return }
                // 若旧 WebSocket 连接在后台已静默失效，自动重建连接并重试一次
                tearDownTransport()
                try await connectIfNeeded()
                iq = try await sendIQ(xmlns: "http://weaver.com.cn/getConversation", type: "get", jsonBody: "{}")
            }
            guard let session = empSession else { return }
            let rawText = iq.firstChild(named: "query")?.text ?? "{}"
            guard let data = rawText.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rawList = obj["conversations"] as? [[String: Any]] else {
                return
            }

            let myId = session.userId
            var parsed: [OAChatConversation] = []
            var singlePeerIds: [String] = []

            for item in rawList {
                let targetId = Self.str(item["targetid"])
                let targetType = Int(Self.str(item["targettype"])) ?? 0
                if targetType == 8 || targetId.contains("private_") { continue }

                let parts = targetId.split(separator: ",").map(String.init)
                let peerId: String = {
                    if targetType == 1 { return targetId }
                    if parts.count >= 2 { return parts[0] == myId ? parts[1] : parts[0] }
                    return targetId
                }()
                guard !peerId.isEmpty else { continue }

                let objectName = Self.str(item["objectName"])
                let rawContent = Self.str(item["msgcontent"]).isEmpty
                    ? Self.str(item["content"])
                    : Self.str(item["msgcontent"])
                let title = Self.str(item["targetname"]).isEmpty ? "同事 \(peerId)" : Self.str(item["targetname"])
                let sendId = Self.str(item["sendId"])
                let displayContent: String = {
                    if objectName.contains(":withdraw:")
                        || objectName.lowercased() == "withdraw"
                        || (objectName.isEmpty && rawContent.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "withdraw") {
                        return Self.formatWithdrawText(
                            fromUserId: sendId,
                            withdrawUserId: "",
                            withdrawFromUserId: "",
                            myUserId: myId,
                            peerTitle: title
                        )
                    }
                    return Self.formatPreview(content: rawContent, objectName: objectName)
                }()
                let lastTimeMs = Int64(Self.str(item["lasttime"])) ?? 0
                let unread = Int(Self.str(item["unreadcount"])) ?? 0

                if targetType == 0 {
                    singlePeerIds.append(peerId)
                }

                parsed.append(OAChatConversation(
                    id: peerId,
                    targetId: targetId,
                    targetType: targetType,
                    title: title,
                    lastContent: displayContent,
                    lastTimeMs: lastTimeMs,
                    lastSendId: sendId,
                    lastMsgId: Self.str(item["msgid"]),
                    unreadCount: unread
                ))
            }

            if !singlePeerIds.isEmpty,
               let profiles = await fetchSimpleUserProfiles(ids: singlePeerIds, session: session) {
                for idx in parsed.indices {
                    guard !parsed[idx].isGroup, let prof = profiles[parsed[idx].id] else { continue }
                    if !prof.name.isEmpty { parsed[idx].title = prof.name }
                    parsed[idx].avatarPath = prof.avatarPath
                    parsed[idx].position = prof.position
                    parsed[idx].workStatus = prof.workStatus
                }
            }

            // 保留已手动发起但服务端暂未建档的会话
            let remoteIds = Set(parsed.map(\.id))
            for existing in conversations where !remoteIds.contains(existing.id) && !(messagesByPeer[existing.id]?.isEmpty ?? true) {
                parsed.append(existing)
            }

            if let activePeerId {
                for idx in parsed.indices where parsed[idx].id == activePeerId {
                    parsed[idx].unreadCount = 0
                }
            }

            parsed.sort { $0.lastTimeMs > $1.lastTimeMs }
            let shouldNotify = hasSyncedConversationsOnce
            hasSyncedConversationsOnce = true
            self.conversations = parsed
            OANotificationHelper.updateBadge(count: totalUnreadCount)

            if shouldNotify {
                for conv in parsed where conv.unreadCount > 0 && conv.id != activePeerId && conv.lastSendId != myId && !conv.lastMsgId.isEmpty {
                    if notifiedMsgIds.insert(conv.lastMsgId).inserted {
                        OANotificationHelper.postIncomingNotification(
                            title: conv.title,
                            body: conv.lastContent,
                            peerId: conv.id,
                            badge: totalUnreadCount
                        )
                    }
                }
            } else {
                for conv in parsed where !conv.lastMsgId.isEmpty {
                    notifiedMsgIds.insert(conv.lastMsgId)
                }
            }
            if !singlePeerIds.isEmpty {
                Task { await queryOnlineStatus(userIds: singlePeerIds) }
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func enterConversation(_ conversation: OAChatConversation) {
        activePeerId = conversation.id
        let hadUnread = conversations.first(where: { $0.id == conversation.id })?.unreadCount ?? 0
        clearConversationUnreadLocal(peerId: conversation.id)
        if !conversation.isGroup {
            Task { await queryOnlineStatus(userIds: [conversation.id]) }
        }
        if hadUnread > 0 {
            Task { await sendClearUnreadCount(peerId: conversation.id, isGroup: conversation.isGroup) }
        }
    }

    func leaveConversation(_ peerId: String) {
        if activePeerId == peerId {
            activePeerId = nil
        }
    }

    private func clearConversationUnreadLocal(peerId: String) {
        if let idx = conversations.firstIndex(where: { $0.id == peerId }), conversations[idx].unreadCount != 0 {
            conversations[idx].unreadCount = 0
        }
        OANotificationHelper.updateBadge(count: totalUnreadCount)
    }

    func loadHistory(for conversation: OAChatConversation) async {
        activePeerId = conversation.id
        let hadUnread = conversations.first(where: { $0.id == conversation.id })?.unreadCount ?? 0
        clearConversationUnreadLocal(peerId: conversation.id)
        loadingHistoryPeerId = conversation.id
        defer { if loadingHistoryPeerId == conversation.id { loadingHistoryPeerId = nil } }

        do {
            try await connectIfNeeded()
            guard let session = empSession else { return }
            if hadUnread > 0 {
                await sendClearUnreadCount(peerId: conversation.id, isGroup: conversation.isGroup)
            }

            let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0) * 2
            let queryObj: [String: Any] = [
                "targetId": conversation.id,
                "targetType": conversation.targetType,
                "fromUserId": session.userId,
                "lastTime": nowMs,
                "pageSize": 40,
                "isEM7": true,
            ]
            let qData = try JSONSerialization.data(withJSONObject: queryObj)
            let qStr = String(decoding: qData, as: UTF8.self)
            let iq = try await sendIQ(xmlns: "http://weaver.com.cn/history", type: "get", jsonBody: qStr)

            let rawText = iq.firstChild(named: "query")?.text ?? "{}"
            guard let data = rawText.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let history = obj["history"] as? [[String: Any]] else {
                return
            }

            var loaded: [OAChatMessage] = []
            for item in history {
                if let msg = parseHistoryItem(item, peerId: conversation.id) {
                    loaded.append(msg)
                }
            }
            loaded.sort { $0.sendTimeMs < $1.sendTimeMs }
            if !conversation.isGroup {
                Self.applyReadCascade(messages: &loaded, myUserId: session.userId)
            }
            messagesByPeer[conversation.id] = loaded

            if let idx = conversations.firstIndex(where: { $0.id == conversation.id }) {
                conversations[idx].unreadCount = 0
                if let last = loaded.last {
                    if last.isWithdrawMessage {
                        conversations[idx].lastContent = Self.formatWithdrawText(
                            fromUserId: last.fromUserId,
                            withdrawUserId: last.withdrawUserId,
                            withdrawFromUserId: last.withdrawFromUserId,
                            myUserId: session.userId,
                            peerTitle: conversations[idx].title
                        )
                    } else {
                        conversations[idx].lastContent = last.content
                    }
                    conversations[idx].lastTimeMs = max(conversations[idx].lastTimeMs, last.sendTimeMs)
                }
                OANotificationHelper.updateBadge(count: totalUnreadCount)
            }

            // 向对方发送已读回执（仅在允许发送已读状态时）
            if sendReadReceipts && !conversation.isGroup {
                let unreadIncoming = loaded.filter { $0.fromUserId != session.userId && !$0.read }
                if !unreadIncoming.isEmpty {
                    let ids = unreadIncoming.map(\.id)
                    await sendBatchHasRead(msgIds: ids, peerId: conversation.id)
                    if var current = messagesByPeer[conversation.id] {
                        let idSet = Set(ids)
                        for i in current.indices where idSet.contains(current[i].id) {
                            current[i].read = true
                        }
                        messagesByPeer[conversation.id] = current
                    }
                    await sendClearUnreadCount(peerId: conversation.id, isGroup: false)
                }
            }

            // 查询我发出消息的对方已读状态
            if !conversation.isGroup {
                let myMsgIds = loaded.filter { $0.fromUserId == session.userId && !$0.peerHasRead }.suffix(30).map(\.id)
                if !myMsgIds.isEmpty {
                    await fetchMsgReadInfo(msgIds: myMsgIds, peerId: conversation.id)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 从通讯录对某个同事发起或定位聊天会话
    @discardableResult
    func openOrCreateConversation(with person: OAContactPerson) -> OAChatConversation {
        if let idx = conversations.firstIndex(where: { $0.id == person.id }) {
            if conversations[idx].avatarPath.isEmpty && !person.avatarPath.isEmpty {
                conversations[idx].avatarPath = person.avatarPath
            }
            return conversations[idx]
        }
        let myId = currentUserId
        let rawTarget = myId.isEmpty ? person.id : "\(person.id),\(myId)"
        let conv = OAChatConversation(
            id: person.id,
            targetId: rawTarget,
            targetType: 0,
            title: person.name,
            lastContent: "点击开始 OA 消息对话",
            lastTimeMs: Int64(Date().timeIntervalSince1970 * 1000.0),
            lastSendId: "",
            lastMsgId: "",
            unreadCount: 0,
            avatarPath: person.avatarPath,
            position: person.jobTitle
        )
        conversations.insert(conv, at: 0)
        return conv
    }

    /// 仅在用户主动点击「发送」时向学校 OA IM 服务器发送真实文本消息（支持 reply_msg_id 引用回复）
    func sendTextMessage(to conversation: OAChatConversation, text: String, replyTo: OAChatMessage? = nil) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let msgId = UUID().uuidString.lowercased()
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let pendingMsg = OAChatMessage(
            id: msgId,
            fromUserId: currentUserId,
            targetId: conversation.id,
            objectName: "RC:TxtMsg",
            content: trimmed,
            sendTimeMs: nowMs,
            read: false,
            isSending: true,
            replyMsgId: replyTo?.id ?? ""
        )
        await sendPreparedMessage(to: conversation, pendingMsg: pendingMsg, previewText: trimmed) { session in
            var overrides: [String: Any] = [:]
            if let replyId = replyTo?.id, !replyId.isEmpty {
                overrides["reply_msg_id"] = replyId
            }
            let extraStr = try self.encodeExtra(session: session, msgId: msgId, receiverId: conversation.id, overrides: overrides)
            return [
                "content": trimmed,
                "objectName": "RC:TxtMsg",
                "extra": extraStr,
            ]
        }
    }

    func verifyAndUnlockSecretRecall(input: String, candidateWorkCodes: [String]) -> Bool {
        let entered = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entered.isEmpty else { return false }
        let codes = candidateWorkCodes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != "网页登录" }
        let matched = codes.contains { code in
            String(code.reversed()).caseInsensitiveCompare(entered) == .orderedSame
        }
        if matched {
            secretRecallUnlocked = true
            AppSafetyUnlock.shared.isUnlocked = true
        }
        return matched
    }

    func showTransientNotice(_ message: String, durationSeconds: Double = 2.6) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        transientNoticeTask?.cancel()
        transientNotice = trimmed
        let ns = UInt64(max(1.0, durationSeconds) * 1_000_000_000)
        transientNoticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: ns)
            guard !Task.isCancelled, let self else { return }
            if self.transientNotice == trimmed {
                self.transientNotice = nil
            }
        }
    }

    func lockSecretRecall() {
        secretRecallUnlocked = false
        AppSafetyUnlock.shared.isUnlocked = false
        autoWithdrawPeerId = nil
    }

    func isAutoWithdrawEnabled(for peerId: String) -> Bool {
        secretRecallUnlocked && autoWithdrawPeerId == peerId
    }

    func toggleAutoWithdraw(for peerId: String) {
        guard secretRecallUnlocked else {
            autoWithdrawPeerId = nil
            return
        }
        if autoWithdrawPeerId == peerId {
            autoWithdrawPeerId = nil
        } else {
            autoWithdrawPeerId = peerId
        }
    }

    /// 撤回消息（先发服务端并等待真实回执与历史库二次验证，确认成功后再改为已撤回，绝不假撤回）
    func withdrawMessage(_ message: OAChatMessage, in conversation: OAChatConversation) async {
        guard !message.isWithdrawMessage && !message.isDeletedMessage else { return }
        guard !withdrawingMsgIds.contains(message.id) else { return }
        if message.isSending || message.sendError != nil {
            showTransientNotice("撤回失败：该消息尚未成功送达")
            return
        }
        withdrawingMsgIds.insert(message.id)
        defer { withdrawingMsgIds.remove(message.id) }

        do {
            try await connectIfNeeded()
            guard let session = empSession, let wsTask else { throw OAIMError.disconnected }
            let isFromMe = (message.fromUserId == session.userId)
            if !isFromMe && !secretRecallUnlocked {
                return
            }
            var u: [String: Any] = [
                "msg_id": message.id,
                "withdrawId": message.id,
                "notiType": "noti_withdraw",
                "msgFrom": OAEmpIMSession.presenceDevice,
            ]
            if !isFromMe {
                u["withdrawUserId"] = session.userId
                u["withdrawFromUserId"] = message.fromUserId
            }
            let extraData = try JSONSerialization.data(withJSONObject: u)
            let extraStr = String(decoding: extraData, as: UTF8.self)
            let bodyObj: [String: Any] = [
                "objectName": "RC:InfoNtf",
                "content": "",
                "extra": extraStr,
            ]
            let bodyData = try JSONSerialization.data(withJSONObject: bodyObj)
            let bodyStr = String(decoding: bodyData, as: UTF8.self)
            let toJID = conversation.isGroup
                ? "\(conversation.id)@group.\(session.msgDomain)"
                : "\(conversation.id)|\(session.udid.lowercased())@\(session.msgDomain)"
            let stanza = "<message id='\(Self.escapeXMLAttr(message.id))' to='\(Self.escapeXMLAttr(toJID))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"

            let outcome: WithdrawServerOutcome = await withCheckedContinuation { cont in
                pendingWithdraws[message.id] = cont
                Task {
                    do {
                        try await wsTask.send(.string(stanza))
                    } catch {
                        if let c = self.pendingWithdraws.removeValue(forKey: message.id) {
                            c.resume(returning: .rejected(error.localizedDescription))
                        }
                    }
                }
                Task {
                    try? await Task.sleep(nanoseconds: 8_000_000_000)
                    if let c = self.pendingWithdraws.removeValue(forKey: message.id) {
                        c.resume(returning: .timeout)
                    }
                }
            }

            switch outcome {
            case .rejected(let reason):
                let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                showTransientNotice(trimmed.isEmpty ? "撤回失败" : "撤回失败：\(trimmed)")
                return
            case .timeout:
                showTransientNotice("撤回失败：服务端未响应")
                return
            case .acknowledged:
                break
            }

            // 收到回执后再做一次轻量历史库校验，防止服务端静默拒绝（如跨人撤回或超过撤回时限）导致刷新又恢复
            try? await Task.sleep(nanoseconds: 250_000_000)
            let verified = await verifyMessageWithdrawnOnServer(message: message, conversation: conversation, session: session)
            switch verified {
            case .confirmed(let remoteWithdrawUserId, let remoteWithdrawFromUserId):
                applyLocalWithdraw(
                    peerId: conversation.id,
                    targetMsgId: message.id,
                    withdrawUserId: remoteWithdrawUserId.isEmpty ? session.userId : remoteWithdrawUserId,
                    withdrawFromUserId: remoteWithdrawFromUserId.isEmpty ? message.fromUserId : remoteWithdrawFromUserId,
                    myUserId: session.userId
                )
            case .stillActive:
                if !isFromMe {
                    showTransientNotice("撤回失败：服务端不允许撤回对方消息")
                } else if let limit = session.revokeLimitSec, limit > 0, message.sendTimeMs > 0 {
                    let elapsed = Int((Int64(Date().timeIntervalSince1970 * 1000.0) - message.sendTimeMs) / 1000)
                    if elapsed >= limit {
                        showTransientNotice("撤回失败：已超过可撤回时限（\(Self.formatDurationLimit(limit))）")
                    } else {
                        showTransientNotice("撤回失败")
                    }
                } else {
                    showTransientNotice("撤回失败")
                }
            case .unknown:
                showTransientNotice("撤回失败")
            }
        } catch {
            let msg = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            showTransientNotice(msg.isEmpty ? "撤回失败" : "撤回失败：\(msg)")
        }
    }

    private enum WithdrawVerifyResult {
        case confirmed(withdrawUserId: String, withdrawFromUserId: String)
        case stillActive
        case unknown
    }

    private func verifyMessageWithdrawnOnServer(
        message: OAChatMessage,
        conversation: OAChatConversation,
        session: OAEmpIMSession
    ) async -> WithdrawVerifyResult {
        do {
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
            let upperTime = message.sendTimeMs > 0 ? max(message.sendTimeMs + 60_000, nowMs + 10_000) : (nowMs * 2)
            let queryObj: [String: Any] = [
                "targetId": conversation.id,
                "targetType": conversation.targetType,
                "fromUserId": session.userId,
                "lastTime": upperTime,
                "pageSize": 25,
                "isEM7": true,
            ]
            let qData = try JSONSerialization.data(withJSONObject: queryObj)
            let qStr = String(decoding: qData, as: UTF8.self)
            let iq = try await sendIQ(xmlns: "http://weaver.com.cn/history", type: "get", jsonBody: qStr)
            let rawText = iq.firstChild(named: "query")?.text ?? "{}"
            guard let data = rawText.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let history = obj["history"] as? [[String: Any]] else {
                return .unknown
            }
            for item in history {
                guard let parsed = parseHistoryItem(item, peerId: conversation.id) else { continue }
                if parsed.id == message.id {
                    if parsed.isWithdrawMessage {
                        return .confirmed(
                            withdrawUserId: parsed.withdrawUserId,
                            withdrawFromUserId: parsed.withdrawFromUserId
                        )
                    } else {
                        return .stillActive
                    }
                }
            }
            if message.sendTimeMs > 0 {
                let narrowObj: [String: Any] = [
                    "targetId": conversation.id,
                    "targetType": conversation.targetType,
                    "fromUserId": session.userId,
                    "lastTime": message.sendTimeMs + 5_000,
                    "pageSize": 10,
                    "isEM7": true,
                ]
                let nData = try JSONSerialization.data(withJSONObject: narrowObj)
                let nStr = String(decoding: nData, as: UTF8.self)
                let niq = try await sendIQ(xmlns: "http://weaver.com.cn/history", type: "get", jsonBody: nStr)
                let nText = niq.firstChild(named: "query")?.text ?? "{}"
                if let nd = nText.data(using: .utf8),
                   let nObj = try? JSONSerialization.jsonObject(with: nd) as? [String: Any],
                   let nHistory = nObj["history"] as? [[String: Any]] {
                    for item in nHistory {
                        guard let parsed = parseHistoryItem(item, peerId: conversation.id) else { continue }
                        if parsed.id == message.id {
                            if parsed.isWithdrawMessage {
                                return .confirmed(
                                    withdrawUserId: parsed.withdrawUserId,
                                    withdrawFromUserId: parsed.withdrawFromUserId
                                )
                            } else {
                                return .stillActive
                            }
                        }
                    }
                }
            }
            return .unknown
        } catch {
            return .unknown
        }
    }

    private static func formatDurationLimit(_ seconds: Int) -> String {
        if seconds >= 60 && seconds % 60 == 0 {
            return "\(seconds / 60) 分钟"
        }
        return "\(seconds) 秒"
    }

    static func formatWithdrawText(
        fromUserId: String,
        withdrawUserId: String,
        withdrawFromUserId: String,
        myUserId: String,
        peerTitle: String
    ) -> String {
        let safePeer = peerTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "对方" : peerTitle
        let actor = withdrawUserId.isEmpty ? fromUserId : withdrawUserId
        let originalOwner = withdrawFromUserId.isEmpty ? fromUserId : withdrawFromUserId
        if actor.isEmpty {
            return "撤回了一条消息"
        }
        if actor == myUserId {
            if !originalOwner.isEmpty && originalOwner != myUserId {
                return "你撤回了 \(safePeer) 的一条消息"
            }
            return "你撤回了一条消息"
        } else {
            if originalOwner == myUserId {
                return "\(safePeer) 撤回了你的一条消息"
            }
            return "\(safePeer) 撤回了一条消息"
        }
    }

    /// 删除单条消息（对齐官方 FW:Conop + optype: delmsg 协议，服务端同步删除并移除本地记录）
    func deleteMessage(_ message: OAChatMessage, in conversation: OAChatConversation) async {
        applyLocalDelete(peerId: conversation.id, targetMsgId: message.id)
        do {
            try await connectIfNeeded()
            guard let session = empSession, let wsTask else { return }
            let toMyJID = "\(session.userId)|\(session.udid.lowercased())@\(session.msgDomain)"
            let targetU = conversation.isGroup
                ? conversation.id
                : "\(conversation.id)|\(session.udid.lowercased())"
            let bodyObj: [String: Any] = [
                "objectName": "FW:Conop",
                "content": targetU,
                "extra": [
                    "targetid": targetU,
                    "optype": "delmsg",
                    "opvalue": message.id,
                ],
            ]
            let bodyData = try JSONSerialization.data(withJSONObject: bodyObj)
            let bodyStr = String(decoding: bodyData, as: UTF8.self)
            let stanzaId = UUID().uuidString.lowercased()
            let stanza = "<message id='\(stanzaId)' to='\(Self.escapeXMLAttr(toMyJID))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"
            try await wsTask.send(.string(stanza))
        } catch {
            if !Self.isCancellationError(error) {
                errorMessage = "同步删除失败：\(error.localizedDescription)"
            }
        }
    }

    private func applyLocalWithdraw(
        peerId: String,
        targetMsgId: String,
        withdrawUserId: String,
        withdrawFromUserId: String,
        myUserId: String
    ) {
        if var list = messagesByPeer[peerId], let idx = list.firstIndex(where: { $0.id == targetMsgId }) {
            let orig = list[idx]
            list[idx] = OAChatMessage(
                id: orig.id,
                fromUserId: orig.fromUserId,
                targetId: orig.targetId,
                objectName: ":withdraw:",
                content: "撤回了一条消息",
                sendTimeMs: orig.sendTimeMs,
                read: true,
                peerHasRead: orig.peerHasRead,
                notiType: "noti_withdraw",
                withdrawId: targetMsgId,
                withdrawUserId: withdrawUserId,
                withdrawFromUserId: withdrawFromUserId.isEmpty ? orig.fromUserId : withdrawFromUserId
            )
            messagesByPeer[peerId] = list
            if idx == list.count - 1, let cIdx = conversations.firstIndex(where: { $0.id == peerId }) {
                conversations[cIdx].lastContent = Self.formatWithdrawText(
                    fromUserId: orig.fromUserId,
                    withdrawUserId: withdrawUserId,
                    withdrawFromUserId: withdrawFromUserId.isEmpty ? orig.fromUserId : withdrawFromUserId,
                    myUserId: myUserId,
                    peerTitle: conversations[cIdx].title
                )
            }
        }
    }

    private func applyLocalDelete(peerId: String, targetMsgId: String) {
        guard var list = messagesByPeer[peerId] else { return }
        list.removeAll { $0.id == targetMsgId }
        messagesByPeer[peerId] = list
        if let cIdx = conversations.firstIndex(where: { $0.id == peerId }) {
            conversations[cIdx].lastContent = list.last?.content ?? ""
        }
    }

    /// 发送图片消息（RC:ImgMsg）：上传原图 + 内嵌压缩缩略图
    func sendImageMessage(to conversation: OAChatConversation, imageData: Data, fileName: String = "image.jpg") async {
        let msgId = UUID().uuidString.lowercased()
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let thumb = Self.makeImageThumbnail(from: imageData, maxDimension: 220, jpegQuality: 0.55)
        let localURL = Self.saveTempMediaFile(data: imageData, key: msgId, fileName: fileName)
        let pendingMsg = OAChatMessage(
            id: msgId,
            fromUserId: currentUserId,
            targetId: conversation.id,
            objectName: "RC:ImgMsg",
            content: "[图片]",
            sendTimeMs: nowMs,
            read: false,
            isSending: true,
            imageBase64: thumb?.base64 ?? "",
            localFilePath: localURL?.path ?? ""
        )
        await sendPreparedMessage(to: conversation, pendingMsg: pendingMsg, previewText: "[图片]") { session in
            let mime = fileName.lowercased().hasSuffix(".png") ? "image/png" : "image/jpeg"
            let mediaId = try await self.uploadMedia(
                data: imageData,
                filename: fileName,
                mimeType: mime,
                mediaType: "image",
                from: "image",
                conversation: conversation,
                session: session
            )
            var thumbId = ""
            if let thumbData = thumb?.jpegData {
                thumbId = (try? await self.uploadMedia(
                    data: thumbData,
                    filename: "thumb.jpg",
                    mimeType: "image/jpeg",
                    mediaType: "image",
                    from: "image",
                    conversation: conversation,
                    session: session
                )) ?? ""
            }
            let sizeStr = thumb.map { "\($0.width),\($0.height)" } ?? ""
            let extraStr = try self.encodeExtra(
                session: session,
                msgId: msgId,
                receiverId: conversation.id,
                overrides: [
                    "thumbnailId": thumbId,
                    "imgUrl": mediaId,
                    "imgUri": mediaId,
                    "size": sizeStr,
                ]
            )
            self.updateMessageMetadata(peerId: conversation.id, msgId: msgId) { msg in
                msg.imgUri = mediaId
                msg.thumbnailId = thumbId
            }
            return [
                "objectName": "RC:ImgMsg",
                "imgUri": mediaId,
                "content": thumb?.base64 ?? "",
                "extra": extraStr,
            ]
        }
    }

    /// 发送本地文件或视频（FW:attachmentMsg）；若为视频则自动提取首帧缩略图并附带时长
    func sendFileMessage(to conversation: OAChatConversation, fileURL: URL) async {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }

        guard let fileData = try? Data(contentsOf: fileURL), !fileData.isEmpty else {
            errorMessage = "无法读取所选文件：\(fileURL.lastPathComponent)"
            return
        }
        let fileName = fileURL.lastPathComponent.isEmpty ? "file.bin" : fileURL.lastPathComponent
        let ext = (fileName as NSString).pathExtension.lowercased()
        let isVideo = ["mp4", "mov", "m4v", "webm", "3gp", "avi", "mkv"].contains(ext)

        let msgId = UUID().uuidString.lowercased()
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let localCacheURL = Self.saveTempMediaFile(data: fileData, key: msgId, fileName: fileName)
        let preview = isVideo ? "[视频] \(fileName)" : "[文件] \(fileName)"

        var videoDurationSec = 0
        var thumbResult: (jpegData: Data, base64: String, width: Int, height: Int)? = nil
        if isVideo {
            let meta = await Self.extractVideoThumbnail(url: localCacheURL ?? fileURL)
            videoDurationSec = meta.duration
            thumbResult = meta.thumb
        }

        let pendingMsg = OAChatMessage(
            id: msgId,
            fromUserId: currentUserId,
            targetId: conversation.id,
            objectName: "FW:attachmentMsg",
            content: preview,
            sendTimeMs: nowMs,
            read: false,
            isSending: true,
            imageBase64: thumbResult?.base64 ?? "",
            fileName: fileName,
            fileSize: Int64(fileData.count),
            fileType: ext,
            videoDuration: videoDurationSec,
            localFilePath: localCacheURL?.path ?? fileURL.path
        )

        await sendPreparedMessage(to: conversation, pendingMsg: pendingMsg, previewText: preview) { session in
            var thumbId = ""
            if let thumbData = thumbResult?.jpegData {
                thumbId = (try? await self.uploadMedia(
                    data: thumbData,
                    filename: "thumb.jpg",
                    mimeType: "image/jpeg",
                    mediaType: "image",
                    from: "image",
                    conversation: conversation,
                    session: session
                )) ?? ""
            }
            let mime = Self.mimeType(forExtension: ext)
            let mediaId = try await self.uploadMedia(
                data: fileData,
                filename: fileName,
                mimeType: mime,
                mediaType: "file",
                from: "file",
                conversation: conversation,
                session: session
            )
            var extraOverrides: [String: Any] = [
                "fileid": mediaId,
                "fileSize": fileData.count,
                "file_name": fileName,
                "file_type": ext.isEmpty ? "application/octet-stream" : ext,
            ]
            if isVideo && !thumbId.isEmpty {
                extraOverrides["thumbnail"] = "1"
                extraOverrides["thumbnailId"] = thumbId
                extraOverrides["duration"] = "\(videoDurationSec)"
                if let t = thumbResult {
                    extraOverrides["thumbnailSize"] = "\(t.width),\(t.height)"
                }
            }
            let extraStr = try self.encodeExtra(session: session, msgId: msgId, receiverId: conversation.id, overrides: extraOverrides)
            self.updateMessageMetadata(peerId: conversation.id, msgId: msgId) { msg in
                msg.fileId = mediaId
                msg.thumbnailId = thumbId
            }
            return [
                "objectName": "FW:attachmentMsg",
                "content": fileName,
                "extra": extraStr,
            ]
        }
    }

    /// 发送语音消息（RC:VcMsg）
    func sendVoiceMessage(to conversation: OAChatConversation, audioURL: URL, durationSec: Int, waveformBars: [CGFloat]? = nil) async {
        guard let audioData = try? Data(contentsOf: audioURL), !audioData.isEmpty else {
            errorMessage = "读取录音文件失败"
            return
        }
        let b64 = audioData.base64EncodedString()
        let safeDur = max(1, durationSec)
        let msgId = UUID().uuidString.lowercased()
        if let bars = waveformBars, !bars.isEmpty {
            waveformBarsByMsgId[msgId] = bars
        } else if let wav = OAVoiceRecorder.decodeAMRToWAVData(audioData) {
            waveformBarsByMsgId[msgId] = OAVoiceRecorder.computeWaveformBars(fromWAVData: wav, targetCount: 34)
        }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let pendingMsg = OAChatMessage(
            id: msgId,
            fromUserId: currentUserId,
            targetId: conversation.id,
            objectName: "RC:VcMsg",
            content: "[语音] \(safeDur)\"",
            sendTimeMs: nowMs,
            read: false,
            isSending: true,
            voiceBase64: b64,
            voiceDuration: safeDur,
            localFilePath: audioURL.path
        )
        await sendPreparedMessage(to: conversation, pendingMsg: pendingMsg, previewText: "[语音]") { session in
            let extraStr = try self.encodeExtra(
                session: session,
                msgId: msgId,
                receiverId: conversation.id
            )
            return [
                "objectName": "RC:VcMsg",
                "duration": safeDur,
                "content": b64,
                "extra": extraStr,
            ]
        }
    }

    /// 发送抖一抖（FW:CustomMsg + pushType: weaver_shakeMsg，对齐官方 60 秒冷却）
    func sendShakeMessage(to conversation: OAChatConversation) async {
        let now = Date()
        if let last = lastShakeSentAt[conversation.id], now.timeIntervalSince(last) < 60 {
            let hint = OAChatMessage(
                id: UUID().uuidString.lowercased(),
                fromUserId: currentUserId,
                targetId: conversation.id,
                objectName: "no-shake",
                content: "您发送窗口抖动过于频繁，请稍后再发。",
                sendTimeMs: Int64(now.timeIntervalSince1970 * 1000.0),
                read: true
            )
            var list = messagesByPeer[conversation.id] ?? []
            list.append(hint)
            messagesByPeer[conversation.id] = list
            return
        }

        lastShakeSentAt[conversation.id] = now
        lastShakePeerId = conversation.id
        shakeEventCount += 1

        let msgId = UUID().uuidString.lowercased()
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let pendingMsg = OAChatMessage(
            id: msgId,
            fromUserId: currentUserId,
            targetId: conversation.id,
            objectName: "FW:CustomMsg",
            content: "抖一抖",
            sendTimeMs: nowMs,
            read: false,
            isSending: true,
            pushType: "weaver_shakeMsg"
        )
        await sendPreparedMessage(to: conversation, pendingMsg: pendingMsg, previewText: "[抖一抖]") { session in
            let extraStr = try self.encodeExtra(
                session: session,
                msgId: msgId,
                receiverId: conversation.id,
                overrides: ["pushType": "weaver_shakeMsg"]
            )
            return [
                "objectName": "FW:CustomMsg",
                "content": "抖一抖",
                "extra": extraStr,
            ]
        }
    }

    private func sendPreparedMessage(
        to conversation: OAChatConversation,
        pendingMsg: OAChatMessage,
        previewText: String,
        buildBody: @escaping (OAEmpIMSession) async throws -> [String: Any]
    ) async {
        let msgId = pendingMsg.id
        var list = messagesByPeer[conversation.id] ?? []
        list.append(pendingMsg)
        messagesByPeer[conversation.id] = list
        updateConversationPreview(
            peerId: conversation.id,
            title: conversation.title,
            content: previewText,
            timeMs: pendingMsg.sendTimeMs,
            senderId: currentUserId,
            msgId: msgId,
            incrementUnread: false
        )

        do {
            isManualDisconnect = false
            isConflictDisconnect = false
            try await connectIfNeeded()
            guard let session = empSession, let wsTask else { throw OAIMError.disconnected }

            let bodyObj = try await buildBody(session)
            let bodyData = try JSONSerialization.data(withJSONObject: bodyObj)
            let bodyStr = String(decoding: bodyData, as: UTF8.self)

            let toJID = conversation.isGroup
                ? "\(conversation.id)@group.\(session.msgDomain)"
                : "\(conversation.id)|\(session.udid.lowercased())@\(session.msgDomain)"
            let stanza = "<message id='\(msgId)' to='\(Self.escapeXMLAttr(toJID))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"

            let timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled, let self else { return }
                if self.pendingOutgoing.removeValue(forKey: msgId) != nil {
                    self.markMessageSent(peerId: conversation.id, msgId: msgId, error: "发送超时，未收到服务器回执")
                    self.errorMessage = "消息未确认送达，请检查连接或重试"
                }
            }
            pendingOutgoing[msgId] = (peerId: conversation.id, timeoutTask: timeoutTask)

            try await wsTask.send(.string(stanza))
        } catch {
            pendingOutgoing.removeValue(forKey: msgId)?.timeoutTask.cancel()
            markMessageSent(peerId: conversation.id, msgId: msgId, error: error.localizedDescription)
            errorMessage = "发送失败：\(error.localizedDescription)"
        }
    }

    private func encodeExtra(session: OAEmpIMSession, msgId: String, receiverId: String, overrides: [String: Any] = [:]) throws -> String {
        var extraObj: [String: Any] = [
            "senderid": session.userId,
            "msg_id": msgId,
            "countids": "",
            "receiverids": receiverId,
            "bubblecolor": "",
            "issetted": "",
            "msg_at_userid": "",
        ]
        for (k, v) in overrides {
            extraObj[k] = v
        }
        let extraData = try JSONSerialization.data(withJSONObject: extraObj)
        return String(decoding: extraData, as: UTF8.self)
    }

    private func updateMessageMetadata(peerId: String, msgId: String, mutate: (inout OAChatMessage) -> Void) {
        guard var list = messagesByPeer[peerId],
              let idx = list.firstIndex(where: { $0.id == msgId }) else { return }
        mutate(&list[idx])
        messagesByPeer[peerId] = list
    }

    // MARK: - 媒体上传 / 下载 / 语音播放

    func mediaDownloadURL(mediaId: String, groupId: String? = nil) -> URL? {
        guard !mediaId.isEmpty, let session = empSession else { return nil }
        var comps = URLComponents(url: session.empBaseURL.appendingPathComponent("emp/api/media/get"), resolvingAgainstBaseURL: false)
        var items = [
            URLQueryItem(name: "media_id", value: mediaId),
        ]
        if let groupId, !groupId.isEmpty {
            items.append(URLQueryItem(name: "groupid", value: groupId))
        }
        comps?.queryItems = items
        return comps?.url
    }

    func downloadMediaFile(mediaId: String, groupId: String? = nil, fileName: String? = nil) async throws -> URL {
        guard !mediaId.isEmpty else { throw OAIMError.missingSSO("缺少媒体标识 media_id") }
        let safeName = (fileName ?? "\(mediaId).bin")
            .replacingOccurrences(of: "[/:\\\\]", with: "_", options: .regularExpression)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OAMediaCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent("\(mediaId)_\(safeName)")
        let cacheKey = dest.lastPathComponent
        if FileManager.default.fileExists(atPath: dest.path),
           let attrs = try? FileManager.default.attributesOfItem(atPath: dest.path),
           (attrs[.size] as? Int64 ?? 0) > 0 {
            return dest
        }
        if let inflight = inflightMediaTasks[cacheKey] {
            return try await inflight.value
        }
        let task = Task<URL, Error> {
            try await self.connectIfNeeded()
            guard let session = self.empSession,
                  let url = self.mediaDownloadURL(mediaId: mediaId, groupId: groupId) else {
                throw OAIMError.disconnected
            }
            var req = URLRequest(url: url)
            req.setValue(session.accessToken, forHTTPHeaderField: "emaccesstk")
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty else {
                let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
                throw OAIMError.authFailed("下载媒体失败 (HTTP \(status))")
            }
            try data.write(to: dest)
            return dest
        }
        inflightMediaTasks[cacheKey] = task
        defer { inflightMediaTasks[cacheKey] = nil }
        return try await task.value
    }

    func loadImageData(for msg: OAChatMessage, fullResolution: Bool, groupId: String? = nil) async -> Data? {
        if !msg.localFilePath.isEmpty,
           let local = try? Data(contentsOf: URL(fileURLWithPath: msg.localFilePath)),
           !local.isEmpty {
            return local
        }
        if !fullResolution, let inline = Self.decodeBase64Payload(msg.imageBase64), !inline.isEmpty {
            return inline
        }
        let targetId: String = {
            if fullResolution {
                return msg.imgUri.isEmpty ? msg.thumbnailId : msg.imgUri
            }
            return msg.thumbnailId.isEmpty ? msg.imgUri : msg.thumbnailId
        }()
        if targetId.isEmpty {
            return Self.decodeBase64Payload(msg.imageBase64)
        }
        if let cached = cachedMediaData.object(forKey: targetId as NSString) {
            return cached as Data
        }
        if let url = try? await downloadMediaFile(mediaId: targetId, groupId: groupId, fileName: "\(targetId).jpg"),
           let data = try? Data(contentsOf: url), !data.isEmpty {
            cachedMediaData.setObject(data as NSData, forKey: targetId as NSString, cost: data.count)
            return data
        }
        return Self.decodeBase64Payload(msg.imageBase64)
    }

    func ensureWaveformBars(for message: OAChatMessage) {
        guard message.isVoiceMessage, waveformBarsByMsgId[message.id] == nil else { return }
        let msgId = message.id
        let localPath = message.localFilePath
        let preDecodedB64 = Self.decodeBase64Payload(message.voiceBase64)
        Task.detached(priority: .utility) { [weak self] in
            var raw: Data? = nil
            if !localPath.isEmpty, FileManager.default.fileExists(atPath: localPath) {
                raw = try? Data(contentsOf: URL(fileURLWithPath: localPath))
            }
            if raw == nil || raw?.isEmpty == true {
                raw = preDecodedB64
            }
            guard let payload = raw, payload.starts(with: Data("#!AMR\n".utf8)),
                  let wav = OAVoiceRecorder.decodeAMRToWAVData(payload) else { return }
            let bars = OAVoiceRecorder.computeWaveformBars(fromWAVData: wav, targetCount: 34)
            await MainActor.run { [weak self] in
                self?.waveformBarsByMsgId[msgId] = bars
            }
        }
    }

    func togglePlayPreviewAudio(url: URL) {
        if playingVoiceMsgId == "__preview__" {
            stopVoicePlayback()
            return
        }
        stopVoicePlayback()
        errorMessage = nil
        do {
            let rawData = try Data(contentsOf: url)
            let playableURL: URL
            if rawData.starts(with: Data("#!AMR\n".utf8)),
               let wavData = OAVoiceRecorder.decodeAMRToWAVData(rawData) {
                let cacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("OAVoiceCache", isDirectory: true)
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
                let wavURL = cacheDir.appendingPathComponent("preview_\(url.deletingPathExtension().lastPathComponent).wav")
                try wavData.write(to: wavURL)
                playableURL = wavURL
            } else {
                playableURL = url
            }
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default, options: [])
            try? session.setActive(true)
            #endif
            let player = try AVAudioPlayer(contentsOf: playableURL)
            player.volume = 1.0
            player.prepareToPlay()
            guard player.play() else {
                errorMessage = "无法试听已录制的语音"
                return
            }
            voicePlayer = player
            playingVoiceMsgId = "__preview__"
            playingVoiceDuration = max(0.1, player.duration)
            playingVoiceCurrentTime = 0
            playingVoiceProgress = 0
            startVoicePlaybackTicker()
        } catch {
            errorMessage = "试听失败：\(error.localizedDescription)"
            stopVoicePlayback()
        }
    }

    func togglePlayVoice(message: OAChatMessage, groupId: String? = nil) {
        if playingVoiceMsgId == message.id {
            stopVoicePlayback()
            return
        }
        stopVoicePlayback()
        errorMessage = nil
        Task { [weak self] in
            guard let self else { return }
            do {
                var rawData: Data? = nil
                var rawURL: URL? = nil
                if !message.localFilePath.isEmpty, FileManager.default.fileExists(atPath: message.localFilePath) {
                    let localURL = URL(fileURLWithPath: message.localFilePath)
                    rawData = try? Data(contentsOf: localURL)
                    rawURL = localURL
                }
                if (rawData == nil || rawData?.isEmpty == true), let decoded = Self.decodeBase64Payload(message.voiceBase64), !decoded.isEmpty {
                    rawData = decoded
                }
                if (rawData == nil || rawData?.isEmpty == true), !message.fileId.isEmpty {
                    let dl = try await downloadMediaFile(mediaId: message.fileId, groupId: groupId, fileName: "\(message.fileId).amr")
                    rawData = try? Data(contentsOf: dl)
                    rawURL = dl
                }
                guard let payload = rawData, !payload.isEmpty else {
                    errorMessage = "语音数据为空或格式不支持"
                    return
                }

                let cacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("OAVoiceCache", isDirectory: true)
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

                let playableURL: URL
                if payload.starts(with: Data("#!AMR\n".utf8)) {
                    let wavURL = cacheDir.appendingPathComponent("\(message.id).wav")
                    var wavDataCache: Data? = nil
                    if !FileManager.default.fileExists(atPath: wavURL.path) {
                        guard let wavData = OAVoiceRecorder.decodeAMRToWAVData(payload) else {
                            errorMessage = "AMR 语音解码失败"
                            return
                        }
                        try wavData.write(to: wavURL)
                        wavDataCache = wavData
                    } else if waveformBarsByMsgId[message.id] == nil {
                        wavDataCache = try? Data(contentsOf: wavURL)
                    }
                    if let w = wavDataCache, waveformBarsByMsgId[message.id] == nil {
                        waveformBarsByMsgId[message.id] = OAVoiceRecorder.computeWaveformBars(fromWAVData: w, targetCount: 34)
                    }
                    playableURL = wavURL
                } else if let rawURL, rawURL.pathExtension.lowercased() != "amr" {
                    playableURL = rawURL
                } else {
                    let ext = Self.detectAudioExtension(data: payload)
                    let cached = cacheDir.appendingPathComponent("\(message.id).\(ext)")
                    if !FileManager.default.fileExists(atPath: cached.path) {
                        try payload.write(to: cached)
                    }
                    playableURL = cached
                }

                #if os(iOS)
                let session = AVAudioSession.sharedInstance()
                try? session.setCategory(.playback, mode: .default, options: [])
                try? session.setActive(true)
                #endif
                let player = try AVAudioPlayer(contentsOf: playableURL)
                player.volume = 1.0
                player.prepareToPlay()
                guard player.play() else {
                    errorMessage = "无法播放该语音消息"
                    return
                }
                voicePlayer = player
                playingVoiceMsgId = message.id
                playingVoiceDuration = max(0.1, player.duration)
                playingVoiceCurrentTime = 0
                playingVoiceProgress = 0
                startVoicePlaybackTicker()
            } catch {
                errorMessage = "语音播放失败：\(error.localizedDescription)"
                stopVoicePlayback()
            }
        }
    }

    private func startVoicePlaybackTicker() {
        voicePlayCheckTask?.cancel()
        voicePlayCheckTask = Task { [weak self] in
            while !Task.isCancelled, let self, let p = self.voicePlayer {
                if !p.isPlaying {
                    self.stopVoicePlayback()
                    break
                }
                let dur = max(0.1, p.duration)
                self.playingVoiceDuration = dur
                self.playingVoiceCurrentTime = p.currentTime
                self.playingVoiceProgress = min(1.0, max(0.0, p.currentTime / dur))
                try? await Task.sleep(nanoseconds: 40_000_000)
            }
        }
    }

    func stopVoicePlayback() {
        voicePlayCheckTask?.cancel()
        voicePlayCheckTask = nil
        voicePlayer?.stop()
        voicePlayer = nil
        playingVoiceMsgId = nil
        playingVoiceProgress = 0
        playingVoiceCurrentTime = 0
        playingVoiceDuration = 0
    }

    private func uploadMedia(
        data: Data,
        filename: String,
        mimeType: String,
        mediaType: String,
        from: String,
        conversation: OAChatConversation,
        session: OAEmpIMSession
    ) async throws -> String {
        let boundary = "----AkszyMedia\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        let fields: [(String, String)] = [
            ("type", mediaType),
            ("from", from),
            ("targetid", conversation.id),
            ("touserids", conversation.isGroup ? "" : conversation.id),
            ("togroupids", conversation.isGroup ? conversation.id : ""),
        ]
        var body = Data()
        for (k, v) in fields {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"media\"; filename=\"\(filename)\"\r\nContent-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        var req = URLRequest(url: session.empBaseURL.appendingPathComponent("emp/api/media/upload"))
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue(session.accessToken, forHTTPHeaderField: "emaccesstk")
        req.setValue(session.accessToken, forHTTPHeaderField: "access_token")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (respData, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
              (json["errcode"] as? Int ?? -1) == 0,
              let mediaId = json["media_id"] as? String, !mediaId.isEmpty else {
            let msg = ((try? JSONSerialization.jsonObject(with: respData) as? [String: Any])?["errmsg"] as? String) ?? "HTTP \(status)"
            throw OAIMError.authFailed("上传失败：\(msg)")
        }
        return mediaId
    }

    // MARK: - EMP 认证与令牌获取

    private func authenticateEMPAndGetIMToken() async throws -> OAEmpIMSession {
        let appTest = try await OANet.getOAJSON("/api/ec/dev/app/test")
        let ssoObj = try await OANet.getOAJSON("/api/ec/dev/app/getSSOCode")

        let ecId = Self.str(appTest["ec_id"])
        let keycode = Self.str(ssoObj["keycode"])
        let emURLStr = Self.str(appTest["em_url_open"]).isEmpty ? "http://oa.akszy.com:8999" : Self.str(appTest["em_url_open"])
        guard let empBase = URL(string: emURLStr), !ecId.isEmpty, !keycode.isEmpty else {
            throw OAIMError.missingSSO("无法从 OA 获取 E-Mobile 单点凭据（ec_id/keycode 为空）")
        }

        let loginURL = empBase.appendingPathComponent("emp/passport/eclogin")
        let loginPayload: [String: Any] = [
            "ec_auth_code": keycode,
            "ec_id": ecId,
            "login_type": 1,
            "client_type": 5,
            "lang_type": "zh",
            "os_version": "web",
            "user_agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
            "client_model": "iframe",
            "client_version": "20240822sp2",
            "account_type": 0,
        ]
        let loginJSON = try await postEMPJSON(url: loginURL, json: loginPayload, accessToken: nil)
        guard (loginJSON["errcode"] as? Int ?? -1) == 0,
              let accessToken = loginJSON["access_token"] as? String, !accessToken.isEmpty else {
            let msg = Self.str(loginJSON["errmsg"])
            throw OAIMError.authFailed(msg.isEmpty ? "eclogin 失败" : msg)
        }
        let userId = Self.str(loginJSON["base_user_id"])
        let userName = Self.str(loginJSON["base_user_name"])

        let tokenURL = empBase.appendingPathComponent("emp/api/msg/gettoken")
        let tokenJSON = try await getEMPJSON(url: tokenURL, accessToken: accessToken)
        guard (tokenJSON["errcode"] as? Int ?? -1) == 0,
              let msgToken = tokenJSON["msg_token"] as? String, !msgToken.isEmpty else {
            let msg = Self.str(tokenJSON["errmsg"])
            throw OAIMError.authFailed(msg.isEmpty ? "gettoken 失败" : msg)
        }

        let host = Self.str(tokenJSON["pc_api_ip"]).isEmpty ? Self.str(tokenJSON["api_ip"]) : Self.str(tokenJSON["pc_api_ip"])
        let port = Self.str(tokenJSON["pc_port"]).isEmpty ? "7070" : Self.str(tokenJSON["pc_port"])
        let domain = Self.str(tokenJSON["msg_domain"]).isEmpty ? "weaver" : Self.str(tokenJSON["msg_domain"])
        let msgUserId = Self.str(tokenJSON["msg_user_id"]).isEmpty ? userId : Self.str(tokenJSON["msg_user_id"])
        let udid = Self.str(tokenJSON["msg_udid"])
        let encrypt = (tokenJSON["pc_encrypt"] as? Int ?? 0) == 1
        let revokeLimit: Int? = {
            if let n = tokenJSON["revoke_limit"] as? Int { return n }
            if let s = tokenJSON["revoke_limit"] as? String, let n = Int(s) { return n }
            return nil
        }()

        return OAEmpIMSession(
            empBaseURL: empBase,
            accessToken: accessToken,
            userId: msgUserId,
            userName: userName,
            udid: udid,
            msgToken: msgToken,
            msgDomain: domain,
            wsHost: host.isEmpty ? "oa.akszy.com" : host,
            wsPort: port,
            wsEncrypt: encrypt,
            revokeLimitSec: revokeLimit
        )
    }

    private struct SimpleUserProfile {
        let name: String
        let avatarPath: String
        let position: String
        let workStatus: String
        let workStatusText: String
        let workStatusIcon: String
    }

    private func fetchSimpleUserProfiles(ids: [String], session: OAEmpIMSession) async -> [String: SimpleUserProfile]? {
        let unique = Array(Set(ids))
        guard !unique.isEmpty else { return [:] }
        let url = session.empBaseURL.appendingPathComponent("emp/api/msg/userinfo/simplelist")
        let body: [String: Any] = ["userlist": unique, "grouplist": [], "agentlist": [], "tenantlist": []]
        guard let res = try? await postEMPJSON(url: url, json: body, accessToken: session.accessToken),
              let arr = res["userlist"] as? [[String: Any]] else {
            return nil
        }
        var out: [String: SimpleUserProfile] = [:]
        for u in arr {
            let id = Self.str(u["base_user_id"]).isEmpty ? Self.str(u["id"]) : Self.str(u["base_user_id"])
            guard !id.isEmpty else { continue }
            let name = Self.str(u["base_user_name"]).isEmpty ? Self.str(u["name"]) : Self.str(u["base_user_name"])
            let avatarObj = u["avatar"] as? [String: Any]
            let avatar = Self.str(avatarObj?["media_id"])
            let pos = Self.str(u["position"])
            let wsIconRaw = Self.str(u["work_cond_icon"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let wsIconClean = (wsIconRaw.contains("/") || wsIconRaw.contains(".")) ? "" : wsIconRaw
            let wsText = Self.str(u["work_cond_txt"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let ws = [wsIconClean, wsText]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            out[id] = SimpleUserProfile(
                name: name,
                avatarPath: avatar,
                position: pos,
                workStatus: ws,
                workStatusText: wsText,
                workStatusIcon: wsIconClean
            )
        }
        return out
    }

    // MARK: - WebSocket XMPP 握手与消息收发引擎

    private func openWebSocketAndAuthenticate(session: OAEmpIMSession) async throws {
        tearDownTransport()
        guard let url = session.wsURL else { throw OAIMError.authFailed("无效 WebSocket 地址") }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 300
        cfg.timeoutIntervalForResource = 0
        let urlSession = URLSession(configuration: cfg)
        self.wsSession = urlSession

        var req = URLRequest(url: url)
        req.setValue("xmpp", forHTTPHeaderField: "Sec-WebSocket-Protocol")
        let task = urlSession.webSocketTask(with: req)
        self.wsTask = task
        self.handshakeStage = .waitOpen1
        task.resume()

        startReceiveLoop(task: task, session: session)

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.handshakeContinuation = cont
            Task {
                do {
                    try await task.send(.string("<open to='\(Self.escapeXMLAttr(session.msgDomain))' xmlns='urn:ietf:params:xml:ns:xmpp-framing' version='1.0'/>"))
                } catch {
                    if let pending = self.handshakeContinuation {
                        self.handshakeContinuation = nil
                        pending.resume(throwing: error)
                    }
                }
            }
        }
    }

    private func startReceiveLoop(task: URLSessionWebSocketTask, session: OAEmpIMSession) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let msg = try await task.receive()
                    let text: String
                    switch msg {
                    case .string(let s): text = s
                    case .data(let d): text = String(decoding: d, as: UTF8.self)
                    @unknown default: continue
                    }
                    await self.handleWebSocketFrame(text, session: session, task: task)
                } catch {
                    if !Task.isCancelled {
                        self.handleTransportFailure(error)
                    }
                    break
                }
            }
        }
    }

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        lastPongAt = Date()
        pendingHeartbeatId = nil
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                guard !Task.isCancelled, let self, self.isConnected, let task = self.wsTask else { break }
                if self.pendingHeartbeatId != nil && Date().timeIntervalSince(self.lastPongAt) > 25 {
                    self.handleTransportFailure(OAIMError.disconnected)
                    break
                }
                let hbId = "hb_\(UUID().uuidString.prefix(8))"
                self.pendingHeartbeatId = hbId
                let ping = "<iq id='\(hbId)' xmlns='jabber:client' type='get'><ping xmlns='urn:xmpp:ping'/></iq>"
                do {
                    try await task.send(.string(ping))
                } catch {
                    if !Task.isCancelled {
                        self.handleTransportFailure(error)
                    }
                    break
                }
            }
        }
    }

    private func scheduleReconnect() {
        guard !isManualDisconnect, !isConflictDisconnect else { return }
        reconnectTask?.cancel()
        reconnectAttempt += 1
        let delaySec = min(20, max(2, 1 << min(reconnectAttempt, 4)))
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delaySec) * 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            guard !self.isManualDisconnect, !self.isConflictDisconnect, !self.isConnected else { return }
            await self.ensureConnectedAndRefresh()
        }
    }

    private func handleTransportFailure(_ error: Error) {
        let wasReady = isConnected
        isConnected = false
        heartbeatTask?.cancel()
        heartbeatTask = nil
        pendingHeartbeatId = nil
        wsTask = nil
        if let hc = handshakeContinuation {
            handshakeContinuation = nil
            hc.resume(throwing: error)
        }
        let iqs = pendingIQs
        pendingIQs.removeAll()
        for (_, cont) in iqs {
            cont.resume(throwing: OAIMError.disconnected)
        }
        let outgoing = pendingOutgoing
        pendingOutgoing.removeAll()
        for (msgId, entry) in outgoing {
            entry.timeoutTask.cancel()
            markMessageSent(peerId: entry.peerId, msgId: msgId, error: "连接断开，未确认送达")
        }
        if isConflictDisconnect {
            errorMessage = "当前账号已在其他同类型设备登录，点击重连可重新上线"
            return
        }
        if wasReady {
            errorMessage = "聊天连接已断开，正在自动重连…"
        }
        scheduleReconnect()
    }

    private func handleWebSocketFrame(_ xml: String, session: OAEmpIMSession, task: URLSessionWebSocketTask) async {
        if xml.contains("<conflict") {
            isConflictDisconnect = true
            errorMessage = "当前账号已在其他同类型设备登录，点击重连可重新上线"
        }
        if xml.contains("<close ") && xml.contains("xmpp-framing") {
            handleTransportFailure(OAIMError.disconnected)
            return
        }
        let nodes = OAXMLStanzaParser.parseAll(xml)
        guard !nodes.isEmpty else { return }

        for node in nodes {
            if node.name == "error" || node.name == "stream:error" {
                if node.firstChild(named: "conflict") != nil {
                    isConflictDisconnect = true
                    errorMessage = "当前账号已在其他同类型设备登录，点击重连可重新上线"
                    handleTransportFailure(OAIMError.disconnected)
                    return
                }
                continue
            }

            switch handshakeStage {
            case .waitOpen1:
                if node.name == "open" {
                    handshakeStage = .waitFeatures1
                }
                continue
            case .waitFeatures1:
                handshakeStage = .waitChallenge
                try? await task.send(.string("<auth xmlns='urn:ietf:params:xml:ns:xmpp-sasl' mechanism='CRAM-MD5'/>"))
                continue
            case .waitChallenge:
                if node.name == "challenge",
                   let chalData = Data(base64Encoded: node.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    let hex = Self.hmacMD5Hex(key: session.msgToken, data: chalData)
                    let respPlain = "\(session.xmppNode) \(hex)"
                    let respB64 = Data(respPlain.utf8).base64EncodedString()
                    handshakeStage = .waitAuthResult
                    try? await task.send(.string("<response xmlns='urn:ietf:params:xml:ns:xmpp-sasl'>\(respB64)</response>"))
                } else {
                    completeHandshake(throwing: OAIMError.authFailed("未收到 SASL 质询"))
                }
                continue
            case .waitAuthResult:
                if node.name == "success" {
                    handshakeStage = .waitOpen2
                    try? await task.send(.string("<open to='\(Self.escapeXMLAttr(session.msgDomain))' xmlns='urn:ietf:params:xml:ns:xmpp-framing' version='1.0'/>"))
                } else {
                    completeHandshake(throwing: OAIMError.authFailed("XMPP CRAM-MD5 凭证无效"))
                }
                continue
            case .waitOpen2:
                if node.name == "open" { handshakeStage = .waitFeatures2 }
                continue
            case .waitFeatures2:
                handshakeStage = .waitBind
                let bindXML = "<iq type='set' id='bind_1' xmlns='jabber:client'><bind xmlns='urn:ietf:params:xml:ns:xmpp-bind'><resource>\(Self.escapeXMLText(OAEmpIMSession.clientResource))</resource></bind></iq>"
                try? await task.send(.string(bindXML))
                continue
            case .waitBind:
                handshakeStage = .waitSession
                try? await task.send(.string("<iq type='set' id='sess_1' xmlns='jabber:client'><session xmlns='urn:ietf:params:xml:ns:xmpp-session'/></iq>"))
                continue
            case .waitSession:
                handshakeStage = .ready
                let presId = "\(UUID().uuidString.lowercased()):sendPresence"
                let presXML = "<presence xmlns='jabber:client' id='\(presId)'><device>\(OAEmpIMSession.presenceDevice)</device><priority>1</priority></presence>"
                try? await task.send(.string(presXML))
                completeHandshake(throwing: nil)
                continue
            case .ready, .idle:
                break
            }

            if node.name == "iq", let id = node.attributes["id"] {
                if id.hasPrefix("hb_") {
                    lastPongAt = Date()
                    if pendingHeartbeatId == id { pendingHeartbeatId = nil }
                    continue
                }
                if let cont = pendingIQs.removeValue(forKey: id) {
                    cont.resume(returning: node)
                    continue
                }
            }

            if node.name == "presence" {
                handlePresenceStanza(node)
                continue
            }

            if node.name == "message" {
                await handleIncomingMessageStanza(node, session: session, task: task)
            }
        }
    }

    // MARK: - 在线状态查询与实时 Presence 解析

    func onlineState(for userId: String) -> OAOnlineState {
        onlineStatusByUser[userId] ?? .offline
    }

    func queryOnlineStatus(userIds: [String]) async {
        let unique = Array(Set(userIds.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }))
        guard !unique.isEmpty else { return }
        do {
            try await connectIfNeeded()
            let bodyData = try JSONSerialization.data(withJSONObject: unique)
            let bodyStr = String(decoding: bodyData, as: UTF8.self)
            let iq = try await sendIQ(xmlns: "http://weaver.com.cn/statuswithoutsub", type: "get", jsonBody: bodyStr)
            let rawText = iq.firstChild(named: "query")?.text ?? "[]"
            guard let data = rawText.data(using: .utf8),
                  let parsedAny = try? JSONSerialization.jsonObject(with: data) else { return }
            let entries: [[String: Any]]
            if let arr = parsedAny as? [[String: Any]] {
                entries = arr
            } else if let dict = parsedAny as? [String: Any] {
                if let contentArr = dict["content"] as? [[String: Any]] {
                    entries = contentArr
                } else {
                    entries = [dict]
                }
            } else {
                return
            }
            var updated = onlineStatusByUser
            for entry in entries {
                let allOnline = Set((entry["allOnlineUsers"] as? [Any] ?? []).map { Self.str($0) })
                for uid in allOnline where !uid.isEmpty {
                    updated[uid] = .both
                }
                for raw in (entry["onlineUsers"] as? [Any] ?? []).map({ Self.str($0) }) where !raw.isEmpty {
                    let parts = raw.split(separator: "/", maxSplits: 1).map(String.init)
                    let uid = parts[0]
                    guard !uid.isEmpty, !allOnline.contains(uid) else { continue }
                    let dev = parts.count > 1 ? parts[1] : "pc"
                    updated[uid] = OAOnlineState.fromStatusToken(dev)
                }
                for uid in (entry["offlineUsers"] as? [Any] ?? []).map({ Self.str($0) }) where !uid.isEmpty {
                    updated[uid] = .offline
                }
            }
            onlineStatusByUser = updated
        } catch {
            // 在线状态非关键链路，失败时不弹阻断错误
        }
    }

    private func handlePresenceStanza(_ node: OAXMLNode) {
        let statusText = (node.firstChild(named: "status")?.text ?? "")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = statusText.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            var updated = onlineStatusByUser
            for item in arr {
                for (uid, rawVal) in item {
                    updated[uid] = OAOnlineState.fromStatusToken(Self.str(rawVal))
                }
            }
            onlineStatusByUser = updated
            return
        }
        if let fromAttr = node.attributes["from"], !fromAttr.isEmpty {
            let uid = Self.extractUserId(from: fromAttr)
            guard !uid.isEmpty else { return }
            let presType = (node.attributes["type"] ?? "").lowercased()
            if presType == "unavailable" {
                onlineStatusByUser[uid] = .offline
            } else {
                let dev = node.firstChild(named: "device")?.text ?? "pc"
                onlineStatusByUser[uid] = OAOnlineState.fromStatusToken(dev)
            }
        }
    }

    // MARK: - 个人 OA 资料、头像与工作状态

    @discardableResult
    func fetchMyProfileDetail() async throws -> OAEmpUserDetail {
        let (session, infoJSON) = try await withFreshEmpSession { session in
            let baseURL = session.empBaseURL.appendingPathComponent("emp/api/baseuser/get")
            guard var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
                throw OAIMError.authFailed("EMP 用户信息地址无效")
            }
            comps.queryItems = [URLQueryItem(name: "id", value: session.userId)]
            guard let reqURL = comps.url else {
                throw OAIMError.authFailed("EMP 用户信息地址无效")
            }
            let json = try await self.getEMPJSON(url: reqURL, accessToken: session.accessToken)
            try self.checkEMPError(json, fallback: "读取 OA 个人资料失败")
            return json
        }
        let list = infoJSON["userlist"] as? [[String: Any]] ?? []
        let u = list.first ?? infoJSON

        let depts = (u["deptlist"] as? [[String: Any]] ?? []).first?["path"] as? [String] ?? []
        let avatarObj = u["avatar"] as? [String: Any] ?? [:]

        let rawWCText = Self.str(u["work_cond_txt"]).trimmingCharacters(in: .whitespacesAndNewlines)
        let rawWCIcon = Self.str(u["work_cond_icon"]).trimmingCharacters(in: .whitespacesAndNewlines)
        var cleanWCIcon = (rawWCIcon.contains("/") || rawWCIcon.contains(".")) ? "" : rawWCIcon
        var cleanWCText = rawWCText
        // 某些 E-Mobile 版本 baseuser/get 不返回实时 work_cond_*，兜底从 simplelist 读取（与聊天列表同源）
        if cleanWCText.isEmpty {
            if let simple = await fetchSimpleUserProfiles(ids: [session.userId], session: session),
               let meSimple = simple[session.userId] {
                if !meSimple.workStatusText.isEmpty { cleanWCText = meSimple.workStatusText }
                if cleanWCIcon.isEmpty && !meSimple.workStatusIcon.isEmpty { cleanWCIcon = meSimple.workStatusIcon }
            }
        }

        let detail = OAEmpUserDetail(
            userId: session.userId,
            name: {
                let n = Self.str(u["name"])
                if !n.isEmpty { return n }
                let ubn = Self.str(u["base_user_name"])
                if !ubn.isEmpty { return ubn }
                return Self.str(infoJSON["base_user_name"])
            }(),
            workCode: Self.str(u["workcode"]),
            department: depts.joined(separator: " · "),
            position: Self.str(u["position"]),
            gender: Int(Self.str(u["gender"])) ?? 1,
            mobile: Self.str(u["mobile"]),
            telephone: Self.str(u["telephone"]),
            otherphone: Self.str(u["otherphone"]),
            email: Self.str(u["email"]),
            nickName: Self.str(u["nick_name"]),
            avatarMediaId: Self.str(avatarObj["media_id"]),
            avatarShowName: Self.str(avatarObj["show_name"]),
            avatarShowColor: Self.str(avatarObj["show_color"]).isEmpty ? "#55B1F9" : Self.str(avatarObj["show_color"]),
            workCondText: cleanWCText,
            workCondIcon: cleanWCIcon,
            tenantName: Self.str(u["tenant_name"])
        )
        myEmpProfile = detail

        if workCondPresets.isEmpty {
            let wcURL = session.empBaseURL.appendingPathComponent("emp/api/baseuser/workcond/list")
            if let wcJSON = try? await getEMPJSON(url: wcURL, accessToken: session.accessToken) {
                let sys = wcJSON["syslist"] as? [[String: Any]] ?? []
                let common = wcJSON["commonlist"] as? [[String: Any]] ?? []
                var seenTexts = Set<String>()
                var presets: [OAWorkCondPreset] = []
                for (idx, item) in (sys + common).enumerated() {
                    let txt = Self.str(item["work_cond_txt"]).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !txt.isEmpty, !seenTexts.contains(txt) else { continue }
                    seenTexts.insert(txt)
                    presets.append(OAWorkCondPreset(
                        id: Self.str(item["id"]).isEmpty ? "wc_\(idx)" : Self.str(item["id"]),
                        text: txt,
                        icon: Self.str(item["work_cond_icon"])
                    ))
                }
                workCondPresets = presets
            }
        }
        return detail
    }

    /// 查询任意同事完整个人信息（用于聊天界面右上角「查看个人信息」，复用通讯录详情弹窗）
    func fetchContactDetail(
        userId: String,
        fallbackTitle: String,
        fallbackPosition: String = "",
        fallbackAvatar: String = ""
    ) async -> OAContactPerson {
        let cleanName = fallbackTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackShort = cleanName.count <= 2 ? cleanName : String(cleanName.suffix(2))
        let fallback = OAContactPerson(
            id: userId,
            name: cleanName.isEmpty ? "同事 \(userId)" : cleanName,
            shortName: fallbackShort.isEmpty ? "同" : fallbackShort,
            workcode: "",
            department: "",
            subCompany: "",
            jobTitle: fallbackPosition,
            mobile: "",
            email: "",
            avatarPath: fallbackAvatar
        )
        guard !userId.isEmpty else { return fallback }
        do {
            let session = try await ensureEmpSession()
            guard var comps = URLComponents(url: session.empBaseURL.appendingPathComponent("emp/api/baseuser/get"), resolvingAgainstBaseURL: false) else {
                return fallback
            }
            comps.queryItems = [URLQueryItem(name: "id", value: userId)]
            guard let reqURL = comps.url else { return fallback }
            let infoJSON = try await getEMPJSON(url: reqURL, accessToken: session.accessToken)
            let userList = infoJSON["userlist"] as? [[String: Any]] ?? []
            let u = userList.first ?? infoJSON
            let name = Self.str(u["name"]).isEmpty
                ? (Self.str(u["base_user_name"]).isEmpty ? fallback.name : Self.str(u["base_user_name"]))
                : Self.str(u["name"])
            let short = name.count <= 2 ? name : String(name.suffix(2))
            let deptArr = u["deptlist"] as? [[String: Any]] ?? []
            let rawPath = deptArr.compactMap { Self.str($0["path"]).isEmpty ? Self.str($0["name"]) : Self.str($0["path"]) }.first ?? ""
            let pathParts = rawPath.split(separator: "/").map(String.init).filter { !$0.isEmpty }
            let subCompany = pathParts.count >= 2 ? pathParts.first ?? "" : Self.str(u["tenant_name"])
            let dept = pathParts.last ?? rawPath
            let avatarObj = u["avatar"] as? [String: Any] ?? [:]
            let mediaId = Self.str(avatarObj["media_id"])
            let pos = Self.str(u["position"]).isEmpty ? fallbackPosition : Self.str(u["position"])
            return OAContactPerson(
                id: userId,
                name: name,
                shortName: short.isEmpty ? "同" : short,
                workcode: Self.str(u["workcode"]),
                department: dept,
                subCompany: subCompany,
                jobTitle: pos,
                mobile: Self.str(u["mobile"]),
                email: Self.str(u["email"]),
                avatarPath: mediaId.isEmpty ? fallbackAvatar : mediaId
            )
        } catch {
            return fallback
        }
    }

    func updateMyProfile(
        name: String? = nil,
        gender: Int? = nil,
        email: String? = nil,
        mobile: String? = nil,
        telephone: String? = nil,
        otherphone: String? = nil,
        nickName: String? = nil,
        newAvatarData: Data? = nil
    ) async throws {
        var payload: [String: Any] = [:]
        if let name { payload["base_user_name"] = name.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let gender { payload["gender"] = gender }
        if let email { payload["email"] = email.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let mobile { payload["mobile"] = mobile.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let telephone { payload["telephone"] = telephone.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let otherphone { payload["otherphone"] = otherphone.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let nickName { payload["nick_name"] = nickName.trimmingCharacters(in: .whitespacesAndNewlines) }
        let hasAvatar = newAvatarData.map { !$0.isEmpty } ?? false
        guard !payload.isEmpty || hasAvatar else { return }

        // 写操作（含头像上传与资料更新）禁止自动重放，避免重复上传或重复提交
        let session = try await ensureEmpSession()
        do {
            if let newAvatarData, !newAvatarData.isEmpty {
                let dummyName = (payload["base_user_name"] as? String) ?? myEmpProfile?.name ?? currentUserName
                let dummyConv = OAChatConversation(
                    id: session.userId,
                    targetId: session.userId,
                    targetType: 0,
                    title: dummyName,
                    lastContent: "",
                    lastTimeMs: 0,
                    lastSendId: "",
                    lastMsgId: "",
                    unreadCount: 0
                )
                let uploadedMediaId = try await self.uploadMedia(
                    data: newAvatarData,
                    filename: "avatar.jpg",
                    mimeType: "image/jpeg",
                    mediaType: "image",
                    from: "user",
                    conversation: dummyConv,
                    session: session
                )
                payload["avatar"] = uploadedMediaId
            }
            let res = try await self.postEMPJSON(
                url: session.empBaseURL.appendingPathComponent("emp/api/baseuser/update"),
                json: payload,
                accessToken: session.accessToken
            )
            try self.checkEMPError(res, fallback: "保存个人资料失败")
        } catch {
            if Self.isEMPAuthFailure(error) {
                Self.clearPersistedEmpSession()
                empSession = nil
                throw OAIMError.authFailed("OA 会话已过期，已清理本地凭证，请重试保存")
            }
            throw error
        }
        _ = try? await fetchMyProfileDetail()
    }

    func updateMyWorkStatus(text: String, icon: String = "") async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // 支持自定义任意 emoji 图标或留空（不再强行塞入 😀）；清空状态时 text 与 icon 同时为空
        let rawIcon = icon.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveIcon = trimmed.isEmpty ? "" : ((rawIcon.contains("/") || rawIcon.contains(".")) ? "" : rawIcon)
        // 写操作禁止自动重放，会话失效时仅清理缓存并提示用户重试
        let session = try await ensureEmpSession()
        do {
            guard var comps = URLComponents(url: session.empBaseURL.appendingPathComponent("emp/api/baseuser/workcond/set"), resolvingAgainstBaseURL: false) else {
                throw OAIMError.authFailed("工作状态接口地址无效")
            }
            comps.queryItems = [
                URLQueryItem(name: "work_cond_txt", value: trimmed),
                URLQueryItem(name: "work_cond_icon", value: effectiveIcon),
            ]
            guard let reqURL = comps.url else {
                throw OAIMError.authFailed("工作状态接口地址无效")
            }
            let res = try await self.getEMPJSON(url: reqURL, accessToken: session.accessToken)
            try self.checkEMPError(res, fallback: "设置工作状态失败")
        } catch {
            if Self.isEMPAuthFailure(error) {
                Self.clearPersistedEmpSession()
                empSession = nil
                throw OAIMError.authFailed("OA 会话已过期，已清理本地凭证，请重试保存")
            }
            throw error
        }
        if var cur = myEmpProfile {
            cur.workCondText = trimmed
            cur.workCondIcon = effectiveIcon
            myEmpProfile = cur
        }
    }

    /// 对齐官方 E-Mobile 7 src/common/error.js 的全部无效 token 错误码
    private static let empAuthExpiredErrCodes: Set<Int> = [42001, 41025, 41001, 40001, 125, -3]

    private func checkEMPError(_ json: [String: Any], fallback: String) throws {
        let code = (json["errcode"] as? Int) ?? Int(Self.str(json["errcode"])) ?? 0
        if code != 0 {
            let msg = Self.str(json["errmsg"])
            throw OAIMError.empAPIError(
                httpStatus: 200,
                errCode: code,
                message: msg.isEmpty ? "\(fallback) (errcode \(code))" : msg
            )
        }
    }

    private static func isEMPAuthFailure(_ error: Error) -> Bool {
        guard case let OAIMError.empAPIError(httpStatus, errCode, _) = error else {
            return false
        }
        return httpStatus == 401 || httpStatus == 403 || empAuthExpiredErrCodes.contains(errCode)
    }

    /// 仅限只读查询使用：按 HTTP 401/403 或明确 errcode 自动续签并重试一次
    private func withFreshEmpSession<T>(_ work: (OAEmpIMSession) async throws -> T) async throws -> (OAEmpIMSession, T) {
        let first = try await ensureEmpSession()
        do {
            let out = try await work(first)
            return (first, out)
        } catch {
            guard Self.isEMPAuthFailure(error) else { throw error }
            Self.clearPersistedEmpSession()
            empSession = nil
            let refreshed = try await authenticateEMPAndGetIMToken()
            empSession = refreshed
            Self.savePersistedEmpSession(refreshed)
            currentUserId = refreshed.userId
            currentUserName = refreshed.userName
            let out = try await work(refreshed)
            return (refreshed, out)
        }
    }

    func loadEMPMediaImageData(mediaId: String) async -> Data? {
        guard !mediaId.isEmpty else { return nil }
        if let cached = cachedMediaData.object(forKey: mediaId as NSString) { return cached as Data }
        guard let url = try? await downloadMediaFile(mediaId: mediaId, fileName: "\(mediaId).jpg"),
              let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        cachedMediaData.setObject(data as NSData, forKey: mediaId as NSString, cost: data.count)
        return data
    }

    private static let empKeychainService = "com.akszy.jwgl.emp"

    private static var empKeychainAccount: String {
        let u = (UserDefaults.standard.string(forKey: "active_username") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return u.isEmpty ? "default" : u
    }

    private static func savePersistedEmpSession(_ session: OAEmpIMSession) {
        if let data = try? JSONEncoder().encode(session) {
            Credentials.saveSecretData(data, service: empKeychainService, account: empKeychainAccount)
        }
    }

    private static func loadPersistedEmpSession() -> OAEmpIMSession? {
        guard let data = Credentials.loadSecretData(service: empKeychainService, account: empKeychainAccount) else {
            return nil
        }
        return try? JSONDecoder().decode(OAEmpIMSession.self, from: data)
    }

    private static func clearPersistedEmpSession() {
        Credentials.deleteSecretData(service: empKeychainService, account: empKeychainAccount)
    }

    private func ensureEmpSession() async throws -> OAEmpIMSession {
        if let s = empSession { return s }
        if let cached = Self.loadPersistedEmpSession() {
            empSession = cached
            currentUserId = cached.userId
            currentUserName = cached.userName
            return cached
        }
        let s = try await authenticateEMPAndGetIMToken()
        empSession = s
        Self.savePersistedEmpSession(s)
        currentUserId = s.userId
        currentUserName = s.userName
        return s
    }

    private func completeHandshake(throwing error: Error?) {
        guard let cont = handshakeContinuation else { return }
        handshakeContinuation = nil
        if let error {
            cont.resume(throwing: error)
        } else {
            cont.resume(returning: ())
        }
    }

    private func sendIQ(xmlns: String, type: String, jsonBody: String) async throws -> OAXMLNode {
        guard isConnected, let task = wsTask, let session = empSession else {
            throw OAIMError.disconnected
        }
        let iqId = UUID().uuidString.lowercased()
        let xml = "<iq id='\(iqId)' xmlns='\(Self.escapeXMLAttr(xmlns))' type='\(type)' to='\(Self.escapeXMLAttr(session.msgDomain))'><query>\(Self.escapeXMLText(jsonBody))</query></iq>"

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<OAXMLNode, Error>) in
            pendingIQs[iqId] = cont
            Task {
                do {
                    try await task.send(.string(xml))
                } catch {
                    if let c = self.pendingIQs.removeValue(forKey: iqId) {
                        c.resume(throwing: error)
                    }
                }
            }
            Task {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if let c = self.pendingIQs.removeValue(forKey: iqId) {
                    c.resume(throwing: OAIMError.timeout)
                }
            }
        }
    }

    // MARK: - 实时消息解析与状态更新

    private func handleIncomingMessageStanza(_ node: OAXMLNode, session: OAEmpIMSession, task: URLSessionWebSocketTask) async {
        let msgType = node.attributes["type"] ?? "chat"
        let xmppId = node.attributes["id"] ?? UUID().uuidString.lowercased()
        let fromAttr = node.attributes["from"] ?? ""
        let toAttr = node.attributes["to"] ?? ""

        if msgType == "headline" {
            if let cont = pendingWithdraws.removeValue(forKey: xmppId) {
                cont.resume(returning: .acknowledged)
                return
            }
            if let entry = pendingOutgoing.removeValue(forKey: xmppId) {
                entry.timeoutTask.cancel()
                markMessageSent(peerId: entry.peerId, msgId: xmppId, error: nil)
            }
            return
        }
        if msgType == "error" {
            // 官方 E-Mobile Openfire 拒绝消息/撤回时，会把中文原因放在 <body> 或 <error><text>
            let bodyErr = node.firstChild(named: "body")?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let xmlErr = node.firstChild(named: "text")?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let errText = !bodyErr.isEmpty ? bodyErr : xmlErr
            if let cont = pendingWithdraws.removeValue(forKey: xmppId) {
                cont.resume(returning: .rejected(errText))
                return
            }
            if let entry = pendingOutgoing.removeValue(forKey: xmppId) {
                entry.timeoutTask.cancel()
                markMessageSent(peerId: entry.peerId, msgId: xmppId, error: errText.isEmpty ? "服务端拒绝发送" : errText)
                errorMessage = "消息发送失败：\(errText.isEmpty ? "服务端拒绝" : errText)"
            }
            return
        }
        guard let bodyRaw = node.firstChild(named: "body")?.text,
              let bodyData = bodyRaw.data(using: .utf8),
              let bodyJSON = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] else {
            return
        }

        let objectName = Self.str(bodyJSON["objectName"])
        let senderId = Self.extractUserId(from: fromAttr)
        if objectName == "FW:ClearUnreadCount" {
            let raw = Self.str(bodyJSON["content"])
            let clearedPeer = raw.components(separatedBy: "|").first ?? raw
            if !clearedPeer.isEmpty && raw != "update" {
                if raw == "clearAll" {
                    for idx in conversations.indices { conversations[idx].unreadCount = 0 }
                    OANotificationHelper.updateBadge(count: 0)
                } else {
                    clearConversationUnreadLocal(peerId: clearedPeer)
                }
            }
            return
        }
        if objectName == "FW:CountMsg" {
            let rawIds = Self.str(bodyJSON["content"]).split(separator: ",").map(String.init).filter { !$0.isEmpty }
            if !rawIds.isEmpty {
                markPeerRead(msgIds: Set(rawIds), hintPeerId: senderId, myUserId: session.userId)
            }
            return
        }
        if objectName == "FW:CMDMsg" {
            return
        }
        if objectName == "FW:Conop" {
            let opExtra = Self.decodeJSONObject(bodyJSON["extra"])
            if Self.str(opExtra["optype"]) == "delmsg" {
                let rawTarget = Self.str(opExtra["targetid"]).isEmpty ? Self.str(bodyJSON["content"]) : Self.str(opExtra["targetid"])
                let delPeer = rawTarget.components(separatedBy: "|").first ?? rawTarget
                let delMsgId = Self.str(opExtra["opvalue"])
                if !delPeer.isEmpty && !delMsgId.isEmpty {
                    applyLocalDelete(peerId: delPeer, targetMsgId: delMsgId)
                }
            }
            return
        }

        let isGroup = fromAttr.contains("@group.") || fromAttr.contains("@confirm.group.")
        let isConfirmCopy = fromAttr.contains("@confirm.") || fromAttr.contains("@confirm.group.")
        let extra = Self.decodeJSONObject(bodyJSON["extra"])
        let realSender = Self.str(extra["senderid"]).isEmpty ? senderId : Self.str(extra["senderid"])

        let peerId: String = {
            if isGroup { return senderId }
            if isConfirmCopy, let slash = fromAttr.lastIndex(of: "/") {
                let targetPart = String(fromAttr[fromAttr.index(after: slash)...])
                let extracted = Self.extractUserId(from: targetPart)
                if !extracted.isEmpty { return extracted }
            }
            if realSender == session.userId {
                let rx = Self.str(extra["receiverids"])
                if !rx.isEmpty { return rx }
                return Self.extractUserId(from: toAttr)
            }
            return realSender
        }()
        guard !peerId.isEmpty else { return }

        // 实时接收撤回通知（RC:InfoNtf + noti_withdraw），原地替换为已撤回横幅
        if objectName == "RC:InfoNtf" && Self.str(extra["notiType"]) == "noti_withdraw" {
            let targetWithdrawId = Self.str(extra["withdrawId"]).isEmpty ? Self.str(extra["msg_id"]) : Self.str(extra["withdrawId"])
            let wUser = Self.str(extra["withdrawUserId"]).isEmpty ? realSender : Self.str(extra["withdrawUserId"])
            let wFrom = Self.str(extra["withdrawFromUserId"]).isEmpty ? realSender : Self.str(extra["withdrawFromUserId"])
            if !targetWithdrawId.isEmpty {
                applyLocalWithdraw(
                    peerId: peerId,
                    targetMsgId: targetWithdrawId,
                    withdrawUserId: wUser,
                    withdrawFromUserId: wFrom,
                    myUserId: session.userId
                )
            }
            return
        }

        // 回发已达回执，与官方 Web 端一致
        if !fromAttr.isEmpty && !isConfirmCopy && realSender != session.userId {
            let confirmNode = fromAttr.components(separatedBy: "@").first ?? fromAttr
            let receipt = "<message id='\(Self.escapeXMLAttr(xmppId))' to='\(Self.escapeXMLAttr(confirmNode))@confirm.\(Self.escapeXMLAttr(session.msgDomain))' from='\(Self.escapeXMLAttr(toAttr.isEmpty ? session.fullJID : toAttr))' type='headline'/>"
            try? await task.send(.string(receipt))
        }

        let msgId = Self.str(extra["msg_id"]).isEmpty ? xmppId : Self.str(extra["msg_id"])
        if let entry = pendingOutgoing.removeValue(forKey: msgId) {
            entry.timeoutTask.cancel()
            markMessageSent(peerId: entry.peerId, msgId: msgId, error: nil)
        }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let isViewing = (activePeerId == peerId)
        let parsedMsg = Self.buildChatMessage(
            id: msgId,
            fromUserId: realSender,
            targetId: peerId,
            bodyJSON: bodyJSON,
            sendTimeMs: nowMs,
            read: realSender == session.userId || (isViewing && sendReadReceipts),
            peerHasRead: false
        )
        let content = parsedMsg.content

        var list = messagesByPeer[peerId] ?? []
        if !list.contains(where: { $0.id == msgId }) {
            list.append(parsedMsg)
            if !isGroup {
                Self.applyReadCascade(messages: &list, myUserId: session.userId)
            }
            messagesByPeer[peerId] = list
        }

        if parsedMsg.isShakeMessage && !isConfirmCopy && realSender != session.userId {
            lastShakePeerId = peerId
            shakeEventCount += 1
        }

        let existingTitle = conversations.first(where: { $0.id == peerId })?.title
        updateConversationPreview(
            peerId: peerId,
            title: existingTitle ?? "同事 \(peerId)",
            content: content,
            timeMs: nowMs,
            senderId: realSender,
            msgId: msgId,
            incrementUnread: realSender != session.userId && !isViewing
        )

        if existingTitle == nil, !isGroup,
           let profs = await fetchSimpleUserProfiles(ids: [peerId], session: session),
           let prof = profs[peerId],
           let idx = conversations.firstIndex(where: { $0.id == peerId }) {
            if !prof.name.isEmpty { conversations[idx].title = prof.name }
            conversations[idx].avatarPath = prof.avatarPath
            conversations[idx].position = prof.position
            conversations[idx].workStatus = prof.workStatus
        }

        if realSender != session.userId {
            notifiedMsgIds.insert(msgId)
            if isViewing {
                await sendClearUnreadCount(peerId: peerId, isGroup: isGroup)
                if sendReadReceipts && !isGroup {
                    await sendBatchHasRead(msgIds: [msgId], peerId: peerId)
                }
                OANotificationHelper.updateBadge(count: totalUnreadCount)
            } else {
                let senderTitle = conversations.first(where: { $0.id == peerId })?.title ?? "同事 \(peerId)"
                OANotificationHelper.postIncomingNotification(
                    title: senderTitle,
                    body: content,
                    peerId: peerId,
                    badge: totalUnreadCount
                )
            }
            if secretRecallUnlocked,
               !isGroup,
               !isConfirmCopy,
               !parsedMsg.isSystemBannerMessage,
               autoWithdrawPeerId == peerId,
               let conv = conversations.first(where: { $0.id == peerId }) {
                let targetMsg = parsedMsg
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    await self?.withdrawMessage(targetMsg, in: conv)
                }
            }
        }
    }

    private func sendClearUnreadCount(peerId: String, isGroup: Bool) async {
        guard isConnected, let task = wsTask, let session = empSession else { return }
        let msgId = UUID().uuidString.lowercased()
        let clearTarget = isGroup ? peerId : "\(peerId)|\(session.udid.lowercased())"
        let bodyObj: [String: Any] = [
            "objectName": "FW:ClearUnreadCount",
            "extra": "{}",
            "content": clearTarget,
        ]
        guard let bData = try? JSONSerialization.data(withJSONObject: bodyObj) else { return }
        let bodyStr = String(decoding: bData, as: UTF8.self)
        let myBare = "\(session.xmppNode)@\(session.msgDomain)"
        let xml = "<message id='\(msgId)' to='\(Self.escapeXMLAttr(myBare))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"
        try? await task.send(.string(xml))
    }

    private func sendBatchHasRead(msgIds: [String], peerId: String) async {
        guard isConnected, let task = wsTask, let session = empSession, !msgIds.isEmpty else { return }
        let msgId = UUID().uuidString.lowercased()
        let bodyObj: [String: Any] = [
            "content": msgIds.joined(separator: ","),
            "objectName": "FW:CountMsg",
        ]
        guard let bData = try? JSONSerialization.data(withJSONObject: bodyObj) else { return }
        let bodyStr = String(decoding: bData, as: UTF8.self)
        let toJID = "\(peerId)|\(session.udid.lowercased())@\(session.msgDomain)"
        let xml = "<message id='\(msgId)' to='\(Self.escapeXMLAttr(toJID))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"
        try? await task.send(.string(xml))
    }

    private func fetchMsgReadInfo(msgIds: [String], peerId: String) async {
        guard !msgIds.isEmpty, let session = empSession else { return }
        let qObj: [String: Any] = ["msgids": msgIds.joined(separator: ",")]
        guard let qData = try? JSONSerialization.data(withJSONObject: qObj),
              let iq = try? await sendIQ(xmlns: "http://weaver.com.cn/getMsgReadInfo", type: "get", jsonBody: String(decoding: qData, as: UTF8.self)),
              let rawText = iq.firstChild(named: "query")?.text,
              let data = rawText.data(using: .utf8),
              let map = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        var readMsgIds = Set<String>()
        for (mid, val) in map {
            if let info = val as? [String: Any], let reads = info["read"] as? [Any] {
                let ids = reads.map { Self.str($0) }
                if ids.contains(peerId) {
                    readMsgIds.insert(mid)
                }
            }
        }
        guard !readMsgIds.isEmpty else { return }
        markPeerRead(msgIds: readMsgIds, hintPeerId: peerId, myUserId: session.userId)
    }

    private func markPeerRead(msgIds: Set<String>, hintPeerId: String, myUserId: String) {
        for (peerId, var list) in messagesByPeer {
            if !hintPeerId.isEmpty && peerId != hintPeerId && !list.contains(where: { msgIds.contains($0.id) }) {
                continue
            }
            var touched = false
            for idx in list.indices where msgIds.contains(list[idx].id) {
                if !list[idx].peerHasRead {
                    list[idx].peerHasRead = true
                    touched = true
                }
            }
            if touched {
                let isGroup = conversations.first(where: { $0.id == peerId })?.isGroup ?? false
                if !isGroup {
                    Self.applyReadCascade(messages: &list, myUserId: myUserId)
                }
                messagesByPeer[peerId] = list
            }
        }
    }

    private static func applyReadCascade(messages: inout [OAChatMessage], myUserId: String) {
        var seenPeerReadOrReply = false
        for idx in messages.indices.reversed() {
            if messages[idx].fromUserId == myUserId {
                if seenPeerReadOrReply && !messages[idx].peerHasRead {
                    messages[idx].peerHasRead = true
                } else if messages[idx].peerHasRead {
                    seenPeerReadOrReply = true
                }
            } else if !messages[idx].fromUserId.isEmpty {
                seenPeerReadOrReply = true
            }
        }
    }

    private func parseHistoryItem(_ item: [String: Any], peerId: String) -> OAChatMessage? {
        let fromId = Self.str(item["fromUserId"])
        let sendTimeMs = Int64(Self.str(item["sendTime"])) ?? 0
        let isRead = (item["read"] as? Int ?? Int(Self.str(item["read"])) ?? 0) == 1
        let opBodyStr = Self.str(item["opBody"])
        guard let data = opBodyStr.data(using: .utf8),
              let opBody = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let extra = Self.decodeJSONObject(opBody["extra"])
        let msgId = Self.str(opBody["msgid"]).isEmpty ? Self.str(extra["msg_id"]) : Self.str(opBody["msgid"])
        return Self.buildChatMessage(
            id: msgId.isEmpty ? UUID().uuidString : msgId,
            fromUserId: fromId,
            targetId: peerId,
            bodyJSON: opBody,
            sendTimeMs: sendTimeMs,
            read: isRead,
            peerHasRead: (fromId == currentUserId) ? isRead : false
        )
    }

    private func markMessageSent(peerId: String, msgId: String, error: String?) {
        guard var list = messagesByPeer[peerId],
              let idx = list.firstIndex(where: { $0.id == msgId }) else { return }
        list[idx].isSending = false
        list[idx].sendError = error
        messagesByPeer[peerId] = list
    }

    private func updateConversationPreview(
        peerId: String,
        title: String,
        content: String,
        timeMs: Int64,
        senderId: String,
        msgId: String,
        incrementUnread: Bool
    ) {
        if let idx = conversations.firstIndex(where: { $0.id == peerId }) {
            conversations[idx].lastContent = content
            conversations[idx].lastTimeMs = max(conversations[idx].lastTimeMs, timeMs)
            conversations[idx].lastSendId = senderId
            conversations[idx].lastMsgId = msgId
            if incrementUnread {
                conversations[idx].unreadCount += 1
            }
            conversations.sort { $0.lastTimeMs > $1.lastTimeMs }
        } else {
            conversations.insert(OAChatConversation(
                id: peerId,
                targetId: currentUserId.isEmpty ? peerId : "\(peerId),\(currentUserId)",
                targetType: 0,
                title: title,
                lastContent: content,
                lastTimeMs: timeMs,
                lastSendId: senderId,
                lastMsgId: msgId,
                unreadCount: incrementUnread ? 1 : 0
            ), at: 0)
        }
    }

    // MARK: - HTTP 与编解码工具

    private func parseEMPJSONResponse(data: Data, resp: URLResponse) throws -> [String: Any] {
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else {
            if let errObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let errMsg = Self.str(errObj["errmsg"])
                let errCode = (errObj["errcode"] as? Int) ?? Int(Self.str(errObj["errcode"])) ?? 0
                if !errMsg.isEmpty {
                    throw OAIMError.empAPIError(httpStatus: code, errCode: errCode, message: "\(errMsg) (HTTP \(code))")
                }
                if errCode != 0 {
                    throw OAIMError.empAPIError(httpStatus: code, errCode: errCode, message: "EMP 请求失败 (errcode \(errCode), HTTP \(code))")
                }
            }
            throw OAIMError.empAPIError(httpStatus: code, errCode: 0, message: "EMP 请求失败 (HTTP \(code))")
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw OAIMError.authFailed("EMP 接口返回非 JSON")
        }
        return obj
    }

    private func getEMPJSON(url: URL, accessToken: String) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(accessToken, forHTTPHeaderField: "emaccesstk")
        req.setValue(accessToken, forHTTPHeaderField: "access_token")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        return try parseEMPJSONResponse(data: data, resp: resp)
    }

    private func postEMPJSON(url: URL, json: [String: Any], accessToken: String?) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accessToken {
            req.setValue(accessToken, forHTTPHeaderField: "emaccesstk")
            req.setValue(accessToken, forHTTPHeaderField: "access_token")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: json)
        let (data, resp) = try await URLSession.shared.data(for: req)
        return try parseEMPJSONResponse(data: data, resp: resp)
    }

    private static func hmacMD5Hex(key: String, data: Data) -> String {
        let keyBytes = Array(key.utf8)
        let dataBytes = Array(data)
        var mac = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        CCHmac(CCHmacAlgorithm(kCCHmacAlgMD5), keyBytes, keyBytes.count, dataBytes, dataBytes.count, &mac)
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    private static func extractUserId(from jid: String) -> String {
        let node = jid.components(separatedBy: "@").first ?? jid
        return node.components(separatedBy: "|").first ?? node
    }

    private static func decodeJSONObject(_ raw: Any?) -> [String: Any] {
        if let d = raw as? [String: Any] { return d }
        if let s = raw as? String,
           let data = s.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return obj
        }
        return [:]
    }

    private static func buildChatMessage(
        id: String,
        fromUserId: String,
        targetId: String,
        bodyJSON: [String: Any],
        sendTimeMs: Int64,
        read: Bool,
        peerHasRead: Bool
    ) -> OAChatMessage {
        let rawObjectName = str(bodyJSON["objectName"])
        let extra = decodeJSONObject(bodyJSON["extra"])
        let rawContent = str(bodyJSON["content"])
        let pushType = str(extra["pushType"])
        let notiType = str(extra["notiType"])
        // 与官方 E-Mobile parseMessage/parseHistoryMessage 对齐：服务端落库后会把撤回消息写成 "RC:TxtMsg:withdraw:" 等后缀形式
        let objectName: String = (
            rawObjectName.contains(":withdraw:")
            || rawObjectName.lowercased() == "withdraw"
            || (rawObjectName == "RC:InfoNtf" && notiType == "noti_withdraw")
        ) ? ":withdraw:" : rawObjectName

        let imgUri = str(bodyJSON["imgUri"]).isEmpty ? (str(extra["imgUrl"]).isEmpty ? str(extra["imgUri"]) : str(extra["imgUrl"])) : str(bodyJSON["imgUri"])
        let thumbId = str(extra["thumbnailId"])
        let fileId = str(extra["fileid"]).isEmpty ? str(extra["fileId"]) : str(extra["fileid"])
        let fName = str(extra["file_name"]).isEmpty ? (str(extra["fileName"]).isEmpty ? rawContent : str(extra["fileName"])) : str(extra["file_name"])
        let fSize = Int64(str(extra["fileSize"])) ?? (extra["fileSize"] as? Int64) ?? 0
        let fType = str(extra["file_type"]).isEmpty ? str(extra["fileType"]) : str(extra["file_type"])
        let dur = Int(str(bodyJSON["duration"])) ?? Int(str(extra["duration"])) ?? 0
        let replyId = str(extra["reply_msg_id"])
        let withdrawId = str(extra["withdrawId"])
        let withdrawUserId = str(extra["withdrawUserId"])
        let withdrawFromUserId = str(extra["withdrawFromUserId"])

        let display = formatPreview(content: rawContent, objectName: objectName, extra: extra, duration: dur)
        return OAChatMessage(
            id: id,
            fromUserId: fromUserId,
            targetId: targetId,
            objectName: objectName,
            content: display,
            sendTimeMs: sendTimeMs,
            read: read,
            peerHasRead: peerHasRead,
            imgUri: imgUri,
            thumbnailId: thumbId,
            imageBase64: (objectName == "RC:ImgMsg" && rawContent != "{}") ? rawContent : "",
            voiceBase64: objectName == "RC:VcMsg" ? rawContent : "",
            voiceDuration: objectName == "RC:VcMsg" ? dur : 0,
            fileId: fileId,
            fileName: objectName == "FW:attachmentMsg" ? fName : "",
            fileSize: fSize,
            fileType: fType,
            videoDuration: objectName == "FW:attachmentMsg" ? dur : 0,
            pushType: pushType,
            replyMsgId: replyId,
            notiType: notiType,
            withdrawId: withdrawId,
            withdrawUserId: withdrawUserId,
            withdrawFromUserId: withdrawFromUserId
        )
    }

    private static func formatPreview(content: String, objectName: String, extra: [String: Any] = [:], duration: Int = 0) -> String {
        if objectName.contains(":withdraw:")
            || objectName.lowercased() == "withdraw"
            || (objectName == "RC:InfoNtf" && str(extra["notiType"]) == "noti_withdraw") {
            return "撤回了一条消息"
        }
        switch objectName {
        case "RC:ImgMsg": return "[图片]"
        case "RC:VcMsg": return duration > 0 ? "[语音] \(duration)\"" : "[语音]"
        case "FW:attachmentMsg":
            let name = str(extra["file_name"]).isEmpty ? (str(extra["fileName"]).isEmpty ? content : str(extra["fileName"])) : str(extra["file_name"])
            let ext = (str(extra["file_type"]).isEmpty ? (name as NSString).pathExtension : str(extra["file_type"])).lowercased()
            let isVid = ["mp4", "mov", "m4v", "webm", "3gp", "avi", "mkv"].contains(ext)
            let tag = isVid ? "[视频]" : "[文件]"
            return name.isEmpty ? tag : "\(tag) \(name)"
        case "FW:CustomMsg":
            if str(extra["pushType"]) == "weaver_shakeMsg" { return "[抖一抖]" }
            return content.isEmpty ? "[自定义消息]" : content
        case "weaver_shakeMsg": return "[抖一抖]"
        case "RC:LBSMsg": return "[位置]"
        case "FW:LinkMsg": return content.isEmpty ? "[链接]" : content
        case ":withdraw:": return "撤回了一条消息"
        case "RC:InfoNtf":
            if str(extra["notiType"]) == "noti_withdraw" { return "撤回了一条消息" }
            return content.isEmpty ? "[系统提示]" : content
        default:
            return content.isEmpty ? "[消息]" : content
        }
    }

    private static func decodeBase64Payload(_ raw: String) -> Data? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "{}" else { return nil }
        let pure: String
        if let comma = trimmed.range(of: ";base64,") {
            pure = String(trimmed[comma.upperBound...])
        } else {
            pure = trimmed
        }
        let cleaned = pure.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        return Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters)
    }

    private static func detectAudioExtension(data: Data) -> String {
        if data.starts(with: Data("#!AMR".utf8)) { return "amr" }
        if data.count >= 8, String(data: data.subdata(in: 4..<8), encoding: .ascii) == "ftyp" { return "m4a" }
        if data.starts(with: Data("RIFF".utf8)) { return "wav" }
        if data.starts(with: Data("ID3".utf8)) || (data.count >= 2 && data[0] == 0xFF && (data[1] & 0xE0) == 0xE0) { return "mp3" }
        return "amr"
    }

    private static func saveTempMediaFile(data: Data, key: String, fileName: String) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OAMediaCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = fileName.replacingOccurrences(of: "[/:\\\\]", with: "_", options: .regularExpression)
        let url = dir.appendingPathComponent("\(key)_\(safe)")
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    private static func makeImageThumbnail(from data: Data, maxDimension: CGFloat, jpegQuality: CGFloat) -> (jpegData: Data, base64: String, width: Int, height: Int)? {
        #if os(macOS)
        guard let nsImg = NSImage(data: data) else { return nil }
        let origSize = nsImg.size
        guard origSize.width > 0, origSize.height > 0 else { return nil }
        let scale = min(1.0, maxDimension / max(origSize.width, origSize.height))
        let targetW = max(1, Int(round(origSize.width * scale)))
        let targetH = max(1, Int(round(origSize.height * scale)))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: targetW,
            pixelsHigh: targetH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: targetW, height: targetH)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        nsImg.draw(in: NSRect(x: 0, y: 0, width: targetW, height: targetH), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        guard let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: jpegQuality]) else { return nil }
        return (jpeg, jpeg.base64EncodedString(), targetW, targetH)
        #else
        guard let uiImg = UIImage(data: data) else { return nil }
        let origSize = uiImg.size
        guard origSize.width > 0, origSize.height > 0 else { return nil }
        let scale = min(1.0, maxDimension / max(origSize.width, origSize.height))
        let targetSize = CGSize(width: max(1, round(origSize.width * scale)), height: max(1, round(origSize.height * scale)))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let scaled = renderer.image { _ in
            uiImg.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        guard let jpeg = scaled.jpegData(compressionQuality: jpegQuality) else { return nil }
        return (jpeg, jpeg.base64EncodedString(), Int(targetSize.width), Int(targetSize.height))
        #endif
    }

    private static func extractVideoThumbnail(url: URL) async -> (duration: Int, thumb: (jpegData: Data, base64: String, width: Int, height: Int)?) {
        let asset = AVURLAsset(url: url)
        var resolvedDur = 0
        if #available(macOS 13.0, iOS 16.0, *) {
            if let cmDur = try? await asset.load(.duration) {
                let s = CMTimeGetSeconds(cmDur)
                if s.isFinite && s > 0 { resolvedDur = Int(round(s)) }
            }
        }
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 240, height: 240)
        let cgImg: CGImage?
        if #available(macOS 13.0, iOS 16.0, *) {
            cgImg = try? await gen.image(at: .zero).image
        } else {
            cgImg = nil
        }
        guard let cgImg else {
            return (resolvedDur, nil)
        }
        #if os(macOS)
        let rep = NSBitmapImageRep(cgImage: cgImg)
        guard let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.6]) else {
            return (resolvedDur, nil)
        }
        #else
        let uiImg = UIImage(cgImage: cgImg)
        guard let jpeg = uiImg.jpegData(compressionQuality: 0.6) else {
            return (resolvedDur, nil)
        }
        #endif
        return (resolvedDur, (jpeg, jpeg.base64EncodedString(), cgImg.width, cgImg.height))
    }

    private static func mimeType(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "heic": return "image/heic"
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "m4v": return "video/x-m4v"
        case "webm": return "video/webm"
        case "pdf": return "application/pdf"
        case "doc": return "application/msword"
        case "docx": return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        case "xls": return "application/vnd.ms-excel"
        case "xlsx": return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        case "ppt": return "application/vnd.ms-powerpoint"
        case "pptx": return "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        case "zip": return "application/zip"
        case "txt", "md", "log": return "text/plain"
        default: return "application/octet-stream"
        }
    }

    private static func str(_ val: Any?) -> String {
        if let s = val as? String { return s }
        if let n = val as? NSNumber { return n.stringValue }
        return ""
    }

    private static func escapeXMLText(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func escapeXMLAttr(_ s: String) -> String {
        escapeXMLText(s)
            .replacingOccurrences(of: "'", with: "&apos;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
