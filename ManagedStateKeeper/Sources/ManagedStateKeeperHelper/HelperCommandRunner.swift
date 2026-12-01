//
//  HelperCommandRunner.swift
//  ManagedStateKeeperHelper
//
//  Implements the XPC protocol: runs outset in a fixed mode with output
//  streaming, and writes outset's system-level preferences.
//

import Foundation
import Security
import ManagedStateKeeperXPC
import OutsetEngine

final class HelperCommandRunner: NSObject, HelperXPCProtocol, @unchecked Sendable {
    private let connection: NSXPCConnection
    private let runLock = NSLock()
    private var activeRun: OutsetEngine.PrivilegedRun?

    private static var domain: CFString { StateKeeperConstants.preferenceDomain as CFString }

    init(connection: NSXPCConnection) {
        self.connection = connection
    }

    // MARK: - Runs

    func run(mode: String) {
        let clientProxy = connection.remoteObjectProxy as? HelperXPCClientProtocol

        let engineMode: OutsetEngine.PrivilegedMode
        switch RunMode(rawValue: mode) {
        case .boot: engineMode = .boot
        case .loginPrivileged: engineMode = .login
        case .onDemandPrivileged: engineMode = .onDemand
        case .onDemand, nil:
            clientProxy?.didEncounterError("Unknown run mode: \(mode)")
            clientProxy?.runDidComplete(success: false, exitCode: -1)
            return
        }

        let run = OutsetEngine.PrivilegedRun(mode: engineMode) { [weak self] text in
            let proxy = self?.connection.remoteObjectProxy as? HelperXPCClientProtocol
            for line in text.components(separatedBy: .newlines) where !line.isEmpty {
                proxy?.didReceiveOutput(line)
            }
        }
        runLock.lock()
        guard activeRun == nil else {
            runLock.unlock()
            clientProxy?.didEncounterError("A run is already in progress.")
            return
        }
        activeRun = run
        runLock.unlock()

        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let result = run.run()
            runLock.lock()
            activeRun = nil
            runLock.unlock()

            let proxy = connection.remoteObjectProxy as? HelperXPCClientProtocol
            switch result {
            case .finished(let status):
                proxy?.runDidComplete(success: status == EXIT_SUCCESS, exitCode: status)
            case .busy:
                proxy?.didEncounterError("A run is already in progress.")
                proxy?.runDidComplete(success: false, exitCode: -1)
            }
        }
    }

    func stop() {
        cancelActiveRun()
    }

    func cancelActiveRun() {
        runLock.lock()
        let run = activeRun
        runLock.unlock()
        run?.cancel()
    }

    // MARK: - Preferences
    //
    // Writes land in /Library/Preferences/io.macadmins.Outset.plist
    // (any user, any host), the file the root engine reads. The domain is fixed,
    // only the keys the window edits are accepted, and every write needs an
    // administrator's authorization.

    /// True when `externalForm` is an authorization reference that already
    /// holds the admin right. The helper never prompts: the GUI asked the
    /// administrator, and this only confirms the credential it was given.
    static func isAdminAuthorized(_ externalForm: Data) -> Bool {
        guard externalForm.count == MemoryLayout<AuthorizationExternalForm>.size else { return false }
        var form = AuthorizationExternalForm()
        withUnsafeMutableBytes(of: &form) { buffer in
            _ = externalForm.copyBytes(to: buffer)
        }
        var authRef: AuthorizationRef?
        guard AuthorizationCreateFromExternalForm(&form, &authRef) == errAuthorizationSuccess, let authRef else {
            return false
        }
        defer { AuthorizationFree(authRef, []) }

        return StateKeeperConstants.adminRight.withCString { name in
            var item = AuthorizationItem(name: name, valueLength: 0, value: nil, flags: 0)
            return withUnsafeMutablePointer(to: &item) { itemPointer in
                var rights = AuthorizationRights(count: 1, items: itemPointer)
                let status = AuthorizationCopyRights(authRef, &rights, nil, [.extendRights], nil)
                return status == errAuthorizationSuccess
            }
        }
    }

    func setBoolPreference(key: String, value: Bool, authorization: Data, withReply reply: @escaping (Bool) -> Void) {
        write(key: key, value: value as CFBoolean, authorization: authorization, reply: reply)
    }

    func setIntPreference(key: String, value: Int, authorization: Data, withReply reply: @escaping (Bool) -> Void) {
        write(key: key, value: value as CFNumber, authorization: authorization, reply: reply)
    }

    func setArrayPreference(key: String, value: [String], authorization: Data, withReply reply: @escaping (Bool) -> Void) {
        write(key: key, value: value as CFArray, authorization: authorization, reply: reply)
    }

    func removePreference(key: String, authorization: Data, withReply reply: @escaping (Bool) -> Void) {
        write(key: key, value: nil, authorization: authorization, reply: reply)
    }

    private func write(key: String, value: CFPropertyList?, authorization: Data, reply: @escaping (Bool) -> Void) {
        guard OutsetPreferenceKey.isWritable(key, isForced: Self.isForced),
              Self.isAdminAuthorized(authorization) else {
            reply(false)
            return
        }
        CFPreferencesSetValue(key as CFString, value, Self.domain, kCFPreferencesAnyUser, kCFPreferencesAnyHost)
        reply(CFPreferencesSynchronize(Self.domain, kCFPreferencesAnyUser, kCFPreferencesAnyHost))
    }

    /// A profile forces the key, either as CFPreferences saw it at start-up or in the
    /// managed preferences file as it is now.
    static func isForced(_ key: String) -> Bool {
        CFPreferencesAppValueIsForced(key as CFString, domain)
            || OutsetPreferenceKey.managedFileSetsKey(key)
    }

    // MARK: - Version

    func getHelperVersion(withReply reply: @escaping (String) -> Void) {
        reply(Self.bundleVersion)
    }

    /// The version of the app bundle the helper ships in.
    static let bundleVersion: String = {
        let ownPath = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let infoPlist = ownPath
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Info.plist")
        guard let info = NSDictionary(contentsOf: infoPlist) else { return "unknown" }
        let short = info["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? short : "\(short).\(build)"
    }()
}
