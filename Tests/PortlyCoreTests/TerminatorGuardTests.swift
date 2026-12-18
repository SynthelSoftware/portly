import XCTest

@testable import PortlyCore

final class TerminatorGuardTests: XCTestCase {
    private actor Calls {
        var count = 0
        func record() { count += 1 }
    }

    private var children: [Process] = []

    override func tearDown() {
        children.filter(\.isRunning).forEach { kill($0.processIdentifier, SIGKILL) }
        children = []
        super.tearDown()
    }

    private func spawnSleep() throws -> ProcessIdentity {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        children.append(child)
        return try XCTUnwrap(ProcessInfoReader().identity(of: child.processIdentifier))
    }

    private func politeQuit(_ calls: Calls, returning delivered: Bool) -> @Sendable () async -> Bool {
        {
            await calls.record()
            return delivered
        }
    }

    func testExpectedPathMismatchIsRejected() async throws {
        let identity = try spawnSleep()
        let result = await ProcessTerminator().terminate(identity, expectedPath: "/bin/cat")
        XCTAssertEqual(result, .pidReused)
        XCTAssertTrue(children[0].isRunning)
    }

    func testExpectedPathMatchProceeds() async throws {
        let identity = try spawnSleep()
        let path = try XCTUnwrap(ProcessInfoReader().summary(of: identity.pid)?.path)
        let result = await ProcessTerminator().terminate(identity, expectedPath: path)
        XCTAssertEqual(result, .terminated)
    }

    func testPoliteQuitFalseFallsBackToSIGTERM() async throws {
        let identity = try spawnSleep()
        let calls = Calls()
        let result = await ProcessTerminator().terminate(identity, politeQuit: politeQuit(calls, returning: false))
        XCTAssertEqual(result, .terminated)
        let count = await calls.count
        XCTAssertEqual(count, 1)
    }

    func testPoliteQuitTrueSendsNoSignal() async throws {
        let identity = try spawnSleep()
        let calls = Calls()
        let result = await ProcessTerminator().terminate(
            identity, timeout: .milliseconds(300), politeQuit: politeQuit(calls, returning: true))
        XCTAssertEqual(result, .stillRunning)
        XCTAssertTrue(children[0].isRunning, "a delivered polite quit must replace SIGTERM")
        let count = await calls.count
        XCTAssertEqual(count, 1)
    }

    func testExpectedPathMismatchBlocksPoliteQuitAndForceQuit() async throws {
        let identity = try spawnSleep()
        let calls = Calls()
        let terminator = ProcessTerminator()

        let polite = await terminator.terminate(
            identity, expectedPath: "/bin/cat", politeQuit: politeQuit(calls, returning: true))
        XCTAssertEqual(polite, .pidReused)
        let forced = await terminator.terminate(identity, signal: .kill, expectedPath: "/bin/cat")
        XCTAssertEqual(forced, .pidReused)

        XCTAssertTrue(children[0].isRunning)
        let count = await calls.count
        XCTAssertEqual(count, 0)
    }

    func testPoliteQuitNotCalledOutsidePlainTerminate() async throws {
        let calls = Calls()
        let quit = politeQuit(calls, returning: true)
        let terminator = ProcessTerminator()

        let killed = try spawnSleep()
        let killResult = await terminator.terminate(killed, signal: .kill, politeQuit: quit)
        XCTAssertEqual(killResult, .terminated)

        let alive = try spawnSleep()
        let forged = ProcessIdentity(pid: alive.pid, startTime: alive.startTime + 1)
        let reusedResult = await terminator.terminate(forged, politeQuit: quit)
        XCTAssertEqual(reusedResult, .pidReused)

        let gone = try spawnSleep()
        children[2].terminate()
        children[2].waitUntilExit()
        let goneResult = await terminator.terminate(gone, politeQuit: quit)
        XCTAssertEqual(goneResult, .notFound)

        let me = try XCTUnwrap(ProcessInfoReader().identity(of: getpid()))
        let protectedResult = await terminator.terminate(me, politeQuit: quit)
        XCTAssertEqual(protectedResult, .protected)

        let count = await calls.count
        XCTAssertEqual(count, 0)
    }
}

final class PoliteQuitFallbackTests: XCTestCase {
    func testRefusedPoliteQuitAfterExitSendsNoSignal() async throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        let identity = try XCTUnwrap(ProcessInfoReader().identity(of: child.processIdentifier))

        // The child exits and is reaped while the terminator awaits the closure, as when an app quits on its own.
        let result = await ProcessTerminator().terminate(identity) {
            child.terminate()
            child.waitUntilExit()
            return false
        }
        XCTAssertEqual(result, .terminated)
        XCTAssertEqual(child.terminationReason, .uncaughtSignal)
        XCTAssertEqual(child.terminationStatus, SIGTERM, "only the closure's own SIGTERM reached the child")
    }
}
