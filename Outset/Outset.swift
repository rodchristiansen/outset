//
//  main.swift
//  outset
//
//  Created by Bart Reardon on 1/12/2022.
//
// swift implementation of outset by Joseph Chilcote https://github.com/chilcote/outset
//

import Foundation
import ArgumentParser
import OSLog

// A manual run owns the engine's process-wide state until all of its work
// and logging have finished. Each launchd or CLI invocation has its own process.
final class OutsetRunControl: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var tasks: Set<Process> = []
    let output: @Sendable (String) -> Void

    init(output: @escaping @Sendable (String) -> Void) {
        self.output = output
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func startScript(_ task: Process) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { throw CancellationError() }
        try task.run()
        tasks.insert(task)
    }

    func scriptFinished(_ task: Process) {
        lock.lock()
        defer { lock.unlock() }
        tasks.remove(task)
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
        for task in tasks where task.isRunning {
            task.terminate()
        }
    }
}

var manualRun: OutsetRunControl?

#if MANAGED_STATE_KEEPER
public enum OutsetEngine {
    public enum PrivilegedMode: Sendable {
        case boot, login, onDemand
    }

    public enum RunResult: Sendable {
        case finished(Int32)
        case busy
    }

    public final class PrivilegedRun: Sendable {
        private static let engineLock = NSLock()
        private let mode: PrivilegedMode
        private let control: OutsetRunControl

        public init(mode: PrivilegedMode, output: @escaping @Sendable (String) -> Void) {
            self.mode = mode
            self.control = OutsetRunControl(output: output)
        }

        public func cancel() {
            control.cancel()
        }

        public func run() -> RunResult {
            guard geteuid() == 0 else { return .finished(EXIT_FAILURE) }
            guard Self.engineLock.try() else { return .busy }
            manualRun = control
            defer {
                manualRun = nil
                Self.engineLock.unlock()
            }

            var command = Outset()
            switch mode {
            case .boot: command.boot = true
            case .login: command.loginPrivileged = true
            case .onDemand: command.onDemandPrivileged = true
            }
            do {
                try command.runOutset()
                return .finished(EXIT_SUCCESS)
            } catch is CancellationError {
                return .finished(128 + SIGTERM)
            } catch {
                return .finished(EXIT_FAILURE)
            }
        }
    }

    public static func run(arguments: [String]) {
        Outset.main(arguments)
    }
}
#endif

#if !MANAGED_STATE_KEEPER
@main
#endif
struct Outset: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "outset",
        abstract: "Outset is a utility that automatically processes scripts and/or packages at boot, on demand, or login.")

    @Flag(help: .hidden)
    var debug = false

    @Flag(help: "Used by launchd for scheduled runs at boot")
    var boot = false

    @Flag(help: "Used by launchd for scheduled runs at login")
    var login = false

    @Flag(help: "Used by launchd for scheduled runs at the login window")
    var loginWindow = false

    @Flag(help: "Used by launchd for scheduled privileged runs at login")
    var loginPrivileged = false

    @Flag(help: "Process scripts on demand")
    var onDemand = false

    @Flag(help: "Process scripts on demand with elevated privileges")
    var onDemandPrivileged = false

    @Flag(help: "Manually process scripts in login-every")
    var loginEvery = false

    @Flag(help: "Manually process scripts in login-once")
    var loginOnce = false

    @Flag(help: "Used by launchd to clean up on-demand dir")
    var cleanup = false

    @Option(help: ArgumentHelp("Add one or more users to ignored list", valueName: "username"))
    var addIgnoredUser: [String] = []

    @Option(help: ArgumentHelp("Remove one or more users from ignored list", valueName: "username"))
    var removeIgnoredUser: [String] = []

    @Option(help: ArgumentHelp("Add one or more scripts to override list", valueName: "script"), completion: .file())
    var addOverride: [String] = []

    // maintaining misspelt option as hidden
    @Option(help: .hidden, completion: .file())
    var addOveride: [String] = []

    @Option(help: ArgumentHelp("Remove one or more scripts from override list", valueName: "script"), completion: .file())
    var removeOverride: [String] = []

    // maintaining misspelt option as hidden
    @Option(help: .hidden, completion: .file())
    var removeOveride: [String] = []

    // removed from view in favour for checksum. retained to support backward compatability
    @Option(help: .hidden, completion: .file())
    var computeSHA: [String] = []

    @Option(help: ArgumentHelp("Compute the checksum (SHA256) hash of the given file. Use the keyword 'all' to compute all values and generate a formatted configuration plist", valueName: "file"), completion: .file())
    var checksum: [String] = []

    @Flag(help: .hidden)
    var shasumReport = false

    @Flag(help: .hidden)
    var checksumReport = false

    @Flag(help: .hidden)
    var enableServices = false

    @Flag(help: .hidden)
    var disableServices = false

    @Flag(help: .hidden)
    var serviceStatus = false

    @Flag(help: "Show version number")
    var version = false

    @Flag(help: "Generate a new Ed25519 signing keypair for script signature verification")
    var generateKeypair = false

    @Option(help: ArgumentHelp("Sign one or more script files with the given private key (base64). Embeds the signature as a '# ed25519: <sig>' comment.", valueName: "file"), completion: .file())
    var signScriptFile: [String] = []

    @Option(help: ArgumentHelp("Verify the embedded Ed25519 signature of one or more script files against the given public key (base64). Does not execute the script.", valueName: "file"), completion: .file())
    var verifyScript: [String] = []

    @Option(help: ArgumentHelp("Base64-encoded Ed25519 private key for use with --sign-script-file", valueName: "key"))
    var signingKey: String = ""

    @Option(help: ArgumentHelp("Base64-encoded Ed25519 public key for use with --verify-script", valueName: "key"))
    var publicKey: String = ""

    /// What launchd (or a person) invoked this run for, recorded in session.json
    /// so a reader can tell a boot run from a login one without reading the log.
    var runType: String {
        if boot { return "boot" }
        if login || loginEvery || loginOnce { return "login" }
        if loginWindow { return "loginwindow" }
        if loginPrivileged { return "login-privileged" }
        if onDemand || onDemandPrivileged { return "on-demand" }
        if cleanup { return "cleanup" }
        return "cli"
    }

    mutating func run() throws {
        do {
            try runOutset()
        } catch is OutsetRunError {
            throw ExitCode.failure
        }
    }

    private func checkManualCancellation() throws {
        if manualRun?.isCancelled == true {
            writeLog("Run stopped", logLevel: .error)
            throw CancellationError()
        }
    }

    mutating func runOutset() throws {
        debugMode = debug || outsetDefaults.bool(forKey: "verbose_logging")
        prefs = loadOutsetPreferences()

        // Retention first, then this run's session directory: logs/YYYY-MM-DD/HHMMSS/,
        // holding outset.log beside events.jsonl and session.json.
        OutsetSession.prune(logsDirectory: logDirectory)
        currentSession = OutsetSession(
            logsDirectory: logDirectory,
            version: "\(outsetVersion)",
            runType: runType
        )
        defer { finishOutsetSession() }

        try checkManualCancellation()
        let consoleUser = getConsoleUserInfo().username

        if version {
            printStdOut("\(outsetVersion)")
            if debugMode {
                writeSysReport()
            }
        }

        // Service management
        if enableServices, #available(macOS 13.0, *) {
            let manager = ServiceManager()
            manager.registerDaemons()
        }

        if disableServices, #available(macOS 13.0, *) {
            let manager = ServiceManager()
            manager.removeDaemons()
        }

        if serviceStatus, #available(macOS 13.0, *) {
            let manager = ServiceManager()
            manager.getStatus()
        }
        
        // Combine arrays where names were changed (legacy)
        addOveride += addOverride
        removeOveride += removeOverride
        checksum += computeSHA
        
        // Shorthand instead of a block of if statements using runIf()
        try runIf(boot) { try processBootTasks(prefs: prefs) }
        if loginWindow || login || loginPrivileged || loginEvery || loginOnce {
            let scriptPayloads = getScriptPayloads()
            try runIf(loginWindow) { try processLoginWindowTasks(payload: scriptPayloads) }
            try runIf(login) { try processLoginTasks(consoleUser: consoleUser, payload: scriptPayloads, prefs: prefs) }
            try runIf(loginPrivileged) { try processLoginPrivilegedTasks(consoleUser: consoleUser, payload: scriptPayloads, prefs: prefs) }
            try runIf(loginEvery) { try processLoginEveryTasks(consoleUser: consoleUser, payload: scriptPayloads, prefs: prefs) }
            try runIf(loginOnce) { try processLoginOnceTasks(consoleUser: consoleUser, payload: scriptPayloads, prefs: prefs) }
        }
        try runIf(onDemand) { try processOnDemandTasks(consoleUser: consoleUser) }
        try runIf(onDemandPrivileged) { try processOnDemandPrivilegedTasks(consoleUser: consoleUser) }
        try checkManualCancellation()
        try runIf(addIgnoredUser.count > 0) { try addIgnoredUsers(addIgnoredUser, prefs: &prefs) }
        try runIf(removeIgnoredUser.count > 0) { try removeIgnoredUsers(removeIgnoredUser, prefs: &prefs) }
        try runIf(addOveride.count > 0) { try runAddOveride(addOveride, prefs: &prefs) }
        try runIf(removeOveride.count > 0) { try runRemoveOveride(removeOveride, prefs: &prefs) }
        runIf(checksum.count > 0) { computeChecksum(checksum) }
        runIf(shasumReport || checksumReport) { printChecksumReport() }
        runIf(cleanup) { runCleanup() }
        runIf(generateKeypair) { generateSigningKeypair() }
        if signScriptFile.count > 0 {
            guard !signingKey.isEmpty else {
                printStdErr("--sign-script-file requires --signing-key <private-key-base64>")
                throw ExitCode.failure
            }
            for path in signScriptFile {
                if !signScript(path: path, privateKeyBase64: signingKey) {
                    throw ExitCode.failure
                }
            }
        }
        if verifyScript.count > 0 {
            guard !publicKey.isEmpty else {
                printStdErr("--verify-script requires --public-key <public-key-base64>")
                throw ExitCode.failure
            }
            var allValid = true
            for path in verifyScript {
                let valid = verifyScriptSignature(path: path, publicKeyBase64: publicKey)
                printStdOut("\(path): \(valid ? "OK" : "INVALID")")
                if !valid { allValid = false }
            }
            if !allValid {
                throw ExitCode.failure
            }
        }
    }
}
