import Foundation
import XCTest
@testable import OutsetEngine

final class PrivilegedRunTests: XCTestCase {
    func testStopTerminatesTrackedScriptAndRefusesAnotherLaunch() throws {
        let control = OutsetRunControl { _ in }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sleep")
        task.arguments = ["10"]
        let stopped = expectation(description: "Stopped script exits")
        task.terminationHandler = { _ in stopped.fulfill() }
        try control.startScript(task)

        control.cancel()
        wait(for: [stopped], timeout: 3)
        if task.isRunning {
            kill(task.processIdentifier, SIGKILL)
            task.waitUntilExit()
        }
        control.scriptFinished(task)
        XCTAssertEqual(task.terminationReason, .uncaughtSignal)
        XCTAssertEqual(task.terminationStatus, SIGTERM)

        let next = Process()
        next.executableURL = URL(fileURLWithPath: "/usr/bin/false")
        XCTAssertThrowsError(try control.startScript(next)) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testManualRunRefusesUnprivilegedCaller() throws {
        guard geteuid() != 0 else { throw XCTSkip("Requires an unprivileged test process.") }
        let run = OutsetEngine.PrivilegedRun(mode: .boot) { _ in
            XCTFail("An unauthorized caller must not start the engine.")
        }
        guard case .finished(EXIT_FAILURE) = run.run() else {
            return XCTFail("Expected privilege failure.")
        }
    }
}
