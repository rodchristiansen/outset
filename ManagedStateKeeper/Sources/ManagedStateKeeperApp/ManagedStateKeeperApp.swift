//
//  ManagedStateKeeperApp.swift
//  Managed State Keeper
//
//  SwiftUI window for outset: its preferences, a manual run with live
//  output, and the log of every run.
//

import ManagedStateKeeperHelper
import OutsetEngine
import SwiftUI

@main
struct ManagedStateKeeperEntry {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }
        if URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent == "outset" {
            OutsetEngine.run(arguments: arguments)
            return
        }
        switch arguments.first {
        case "--cli":
            OutsetEngine.run(arguments: Array(arguments.dropFirst()))
        case nil:
            ManagedStateKeeperApp.main()
        case "--helper":
            guard geteuid() == 0 else {
                FileHandle.standardError.write(Data("Helper mode requires root.\n".utf8))
                exit(EXIT_FAILURE)
            }
            HelperDaemon.run()
        default:
            OutsetEngine.run(arguments: arguments)
        }
    }
}

struct ManagedStateKeeperApp: App {
    @State private var xpcClient = XPCClient()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(xpcClient)
                .frame(minWidth: 700, minHeight: 500)
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 850, height: 748)
    }
}
