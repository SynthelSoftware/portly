import XCTest

@testable import PortlyCore

final class KillPolicyRulesTests: XCTestCase {
    private let ownPID: pid_t = 500
    private let ownUID: uid_t = 501

    private func basics(
        pid: pid_t = 900, name: String? = "server", path: String? = "/Users/me/bin/server", uid: uid_t? = 501
    ) -> ProcessBasics {
        let bsd = uid.map {
            BSDInfo(identity: ProcessIdentity(pid: pid, startTime: 1), parentPID: 1, uid: $0, isZombie: false)
        }
        return ProcessBasics(pid: pid, name: name, path: path, bsd: bsd)
    }

    private func policy(_ basics: ProcessBasics, appleSigned: Bool = false, ownUID: uid_t? = nil) -> KillPolicy {
        KillPolicyRules.evaluate(basics, ownPID: ownPID, ownUID: ownUID ?? self.ownUID) { _ in appleSigned }
    }

    func testOrdinaryUserProcessIsAllowed() {
        XCTAssertEqual(policy(basics()), .allowed)
    }

    func testProtectedByPIDAndName() {
        XCTAssertEqual(policy(basics(pid: 1)), .denied(.protectedProcess))
        XCTAssertEqual(policy(basics(pid: 0)), .denied(.protectedProcess))
        for name in ["kernel_task", "launchd", "WindowServer", "loginwindow", "coreaudiod", "securityd"] {
            XCTAssertEqual(policy(basics(name: name)), .denied(.protectedProcess), name)
        }
        let byPath = basics(name: nil, path: "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow")
        XCTAssertEqual(policy(byPath), .denied(.protectedProcess))
    }

    func testSelf() {
        XCTAssertEqual(policy(basics(pid: ownPID)), .denied(.portlyItself))
    }

    func testOtherUser() {
        XCTAssertEqual(policy(basics(uid: 0)), .denied(.otherUser))
        XCTAssertEqual(policy(basics(uid: 0), ownUID: 0), .allowed)
    }

    func testLimitedInfo() {
        XCTAssertEqual(policy(basics(uid: nil)), .denied(.limitedInfo))
        XCTAssertEqual(policy(basics(path: nil)), .denied(.limitedInfo))
    }

    func testSystemPaths() {
        for path in ["/System/Library/x", "/usr/sbin/sshd", "/bin/sleep", "/sbin/x", "/Library/Apple/x"] {
            XCTAssertEqual(policy(basics(path: path)), .needsConfirmation(.systemProcess), path)
        }
        XCTAssertEqual(policy(basics(path: "/usr/local/bin/redis-server")), .allowed)
        XCTAssertEqual(policy(basics(path: "/usrx/bin/thing")), .allowed)
    }

    func testAppleSigned() {
        XCTAssertEqual(policy(basics(path: "/Applications/Safari.app/x"), appleSigned: true),
            .needsConfirmation(.appleSigned))
    }

    func testRealSignatureCheck() {
        XCTAssertTrue(KillPolicyRules.isAppleSigned(path: "/bin/sleep"))
        XCTAssertFalse(KillPolicyRules.isAppleSigned(path: "/nonexistent/binary"))
    }
}
