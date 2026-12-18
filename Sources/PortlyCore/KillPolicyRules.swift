import Darwin
import Foundation
import Security

enum KillPolicyRules {
    static let protectedNames: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "loginwindow", "coreaudiod", "securityd",
    ]

    static let systemPrefixes = ["/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/"]

    static func evaluate(_ basics: ProcessBasics) -> KillPolicy {
        evaluate(basics, ownPID: getpid(), ownUID: getuid(), isAppleSigned: isAppleSigned(path:))
    }

    /// Deny rules come first so that a protected process never degrades to a mere confirmation.
    static func evaluate(
        _ basics: ProcessBasics, ownPID: pid_t, ownUID: uid_t, isAppleSigned: (String) -> Bool
    ) -> KillPolicy {
        if isProtected(pid: basics.pid, name: basics.name, path: basics.path) {
            return .denied(.protectedProcess)
        }
        if basics.pid == ownPID { return .denied(.portlyItself) }
        guard let bsd = basics.bsd, let path = basics.path else { return .denied(.limitedInfo) }
        // Root can signal anyone, so only a non-root caller needs the ownership check.
        if ownUID != 0 && bsd.uid != ownUID { return .denied(.otherUser) }
        if isSystemPath(path) { return .needsConfirmation(.systemProcess) }
        if isAppleSigned(path) { return .needsConfirmation(.appleSigned) }
        return .allowed
    }

    static func isProtected(pid: pid_t, name: String?, path: String?) -> Bool {
        if pid <= 1 { return true }
        if let name, protectedNames.contains(name) { return true }
        if let path, let last = path.split(separator: "/").last, protectedNames.contains(String(last)) {
            return true
        }
        return false
    }

    static func isSystemPath(_ path: String) -> Bool {
        if path.hasPrefix("/usr/local/") { return false }
        return systemPrefixes.contains { path.hasPrefix($0) }
    }

    private static let anchorApple: SecRequirement? = {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString("anchor apple" as CFString, [], &requirement) == errSecSuccess else {
            return nil
        }
        return requirement
    }()

    /// Only the signature chain is checked, not executable pages or bundle resources: this feeds a confirmation
    /// prompt, not a security decision, and hashing a bundle the size of Xcode would stall the scan.
    static func isAppleSigned(path: String) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess,
            let code
        else { return false }
        guard let requirement = anchorApple else { return false }
        let flags = SecCSFlags(rawValue: kSecCSDoNotValidateExecutable | kSecCSDoNotValidateResources)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }
}
