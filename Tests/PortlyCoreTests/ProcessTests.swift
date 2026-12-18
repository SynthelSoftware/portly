import XCTest

@testable import PortlyCore

final class ProcessInfoReaderTests: XCTestCase {
    func testReadsOwnProcess() throws {
        let reader = ProcessInfoReader()
        let details = try XCTUnwrap(reader.details(of: getpid()))
        XCTAssertEqual(details.summary.identity, reader.identity(of: getpid()))
        XCTAssertEqual(details.summary.uid, getuid())
        XCTAssertEqual(details.parentPID, getppid())
        XCTAssertEqual(details.userName, NSUserName())
        XCTAssertEqual(details.summary.path, Bundle.main.executableURL?.resolvingSymlinksInPath().path)
        XCTAssertLessThan(abs(details.startDate.timeIntervalSince(Date())), 24 * 3600)
        XCTAssertEqual(details.summary.killPolicy, .denied(.portlyItself))
    }

    func testMissingProcess() {
        XCTAssertNil(ProcessInfoReader().identity(of: 99_999_999))
        XCTAssertNil(ProcessInfoReader().summary(of: -5))
    }
}

final class ProcessTerminatorTests: XCTestCase {
    private var children: [Process] = []

    override func tearDown() {
        children.filter(\.isRunning).forEach { kill($0.processIdentifier, SIGKILL) }
        children = []
        super.tearDown()
    }

    private func spawn(_ path: String, _ arguments: [String]) throws -> ProcessIdentity {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: path)
        child.arguments = arguments
        try child.run()
        children.append(child)
        return try XCTUnwrap(ProcessInfoReader().identity(of: child.processIdentifier))
    }

    func testTerminatesChild() async throws {
        let identity = try spawn("/bin/sleep", ["30"])
        let result = await ProcessTerminator().terminate(identity)
        XCTAssertEqual(result, .terminated)
    }

    func testForceQuitIgnoringChild() async throws {
        // The shell ignores SIGTERM, so only SIGKILL ends it.
        let identity = try spawn("/bin/sh", ["-c", "trap '' TERM; while :; do sleep 1; done"])
        try await Task.sleep(for: .milliseconds(200))
        let terminator = ProcessTerminator()

        let polite = await terminator.terminate(identity, timeout: .milliseconds(500))
        XCTAssertEqual(polite, .stillRunning)
        let forced = await terminator.terminate(identity, signal: .kill)
        XCTAssertEqual(forced, .terminated)
    }

    func testNotFoundAfterExit() async throws {
        let identity = try spawn("/bin/sleep", ["30"])
        children[0].terminate()
        children[0].waitUntilExit()
        let result = await ProcessTerminator().terminate(identity)
        XCTAssertEqual(result, .notFound)
    }

    func testPIDReuseIsDetected() async throws {
        let identity = try spawn("/bin/sleep", ["30"])
        let forged = ProcessIdentity(pid: identity.pid, startTime: identity.startTime + 1)
        let result = await ProcessTerminator().terminate(forged)
        XCTAssertEqual(result, .pidReused)
        XCTAssertTrue(children[0].isRunning, "nothing may be signalled on a mismatch")
    }

    func testPIDReuseBlocksForceQuit() async throws {
        let identity = try spawn("/bin/sleep", ["30"])
        let stale = ProcessIdentity(pid: identity.pid, startTime: identity.startTime - 1)
        let result = await ProcessTerminator().terminate(stale, signal: .kill)
        XCTAssertEqual(result, .pidReused)
        XCTAssertTrue(children[0].isRunning, "SIGKILL must not be sent on a mismatch")
    }

    func testProtected() async throws {
        let terminator = ProcessTerminator()
        // BSD info of root-owned launchd is unreadable without privileges, so its start time is irrelevant here.
        let launchd = ProcessIdentity(pid: 1, startTime: 0)
        let launchdResult = await terminator.terminate(launchd)
        XCTAssertEqual(launchdResult, .protected)

        let zero = await terminator.terminate(ProcessIdentity(pid: 0, startTime: 0))
        XCTAssertEqual(zero, .protected)

        let me = try XCTUnwrap(ProcessInfoReader().identity(of: getpid()))
        let selfResult = await terminator.terminate(me, signal: .kill)
        XCTAssertEqual(selfResult, .protected)
    }
}
