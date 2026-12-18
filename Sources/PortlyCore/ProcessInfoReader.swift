import Darwin
import Foundation

public struct ProcessInfoReader: Sendable {
    public init() {}

    /// nil when the process no longer exists or BSD info is unreadable.
    public func identity(of pid: pid_t) -> ProcessIdentity? {
        bsdInfo(of: pid)?.identity
    }

    public func summary(of pid: pid_t) -> ProcessSummary? {
        guard let basics = basics(of: pid) else { return nil }
        return basics.summary(policy: KillPolicyRules.evaluate(basics))
    }

    public func details(of pid: pid_t) -> ProcessDetails? {
        let sockets = LibProc.sockets(of: pid)
        guard let basics = basics(of: pid) else { return nil }
        return details(basics, policy: KillPolicyRules.evaluate(basics), sockets: sockets)
    }

    func details(_ basics: ProcessBasics, policy: KillPolicy, sockets: [socket_fdinfo]) -> ProcessDetails {
        ProcessDetails(
            summary: basics.summary(policy: policy),
            parentPID: basics.bsd?.parentPID,
            userName: basics.bsd.flatMap { userName(for: $0.uid) },
            connections: Connection.list(from: sockets)
        )
    }

    /// Everything about a process except its kill policy, which is expensive and cached by the scanner.
    func basics(of pid: pid_t) -> ProcessBasics? {
        let bsd = bsdInfo(of: pid)
        let path = executablePath(of: pid)
        let name = processName(of: pid)
        // With nothing readable at all the process has most likely exited between listing and reading.
        if bsd == nil && path == nil && name == nil { return nil }
        return ProcessBasics(
            pid: pid, name: name, path: path, bsd: bsd, workingDirectory: workingDirectory(of: pid))
    }

    func workingDirectory(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        // vip_path is imported as a MAXPATHLEN CChar tuple; stopping at the first NUL or the tuple's end keeps the
        // read in bounds even if the kernel ever fills it completely.
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        return path.isEmpty ? nil : path
    }

    func bsdInfo(of pid: pid_t) -> BSDInfo? {
        guard pid > 0 else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        let start = UInt64(info.pbi_start_tvsec) * 1_000_000 + UInt64(info.pbi_start_tvusec)
        return BSDInfo(
            identity: ProcessIdentity(pid: pid, startTime: start),
            parentPID: pid_t(bitPattern: info.pbi_ppid),
            uid: info.pbi_uid,
            isZombie: info.pbi_status == SZOMB
        )
    }

    func processName(of pid: pid_t) -> String? {
        // p_name holds up to 2 * MAXCOMLEN bytes plus the terminator.
        var buffer = [CChar](repeating: 0, count: 2 * Int(MAXCOMLEN) + 1)
        guard proc_name(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let name = String(cString: buffer)
        return name.isEmpty ? nil : name
    }

    func executablePath(of pid: pid_t) -> String? {
        // PROC_PIDPATHINFO_MAXSIZE (4 * MAXPATHLEN) is not importable into Swift.
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let path = String(cString: buffer)
        return path.isEmpty ? nil : path
    }

    func userName(for uid: uid_t) -> String? {
        var entry = passwd()
        var result: UnsafeMutablePointer<passwd>?
        var buffer = [CChar](repeating: 0, count: 1024)
        guard getpwuid_r(uid, &entry, &buffer, buffer.count, &result) == 0, result != nil,
            let name = entry.pw_name
        else { return nil }
        return String(cString: name)
    }
}

struct BSDInfo: Hashable, Sendable {
    let identity: ProcessIdentity
    let parentPID: pid_t
    let uid: uid_t
    let isZombie: Bool
}

struct ProcessBasics: Hashable, Sendable {
    let pid: pid_t
    let name: String?
    let path: String?
    let bsd: BSDInfo?
    /// Display only; the kill-policy cache never keys on it.
    var workingDirectory: String? = nil

    var displayName: String {
        if let name { return name }
        if let path, let last = path.split(separator: "/").last { return String(last) }
        return "PID \(pid)"
    }

    /// Start time 0 stands in when BSD info is unreadable; such a process is denied for `.limitedInfo`, and the
    /// terminator's own identity check would reject it anyway.
    var identity: ProcessIdentity {
        bsd?.identity ?? ProcessIdentity(pid: pid, startTime: 0)
    }

    var isLimited: Bool { bsd == nil || path == nil }

    func summary(policy: KillPolicy) -> ProcessSummary {
        ProcessSummary(
            identity: identity, name: displayName, path: path, uid: bsd?.uid, isLimited: isLimited,
            killPolicy: policy, workingDirectory: workingDirectory)
    }
}
