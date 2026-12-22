import Foundation
import Darwin
import ExtensionKit

/// Run the saved argv arrays in order. Only the last stage writes to stdout.
func runWorkflow() throws -> Int32 {
    let file = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        .appendingPathComponent("steps.json")
    let steps = try JSONDecoder().decode([[String]].self, from: Data(contentsOf: file))
    guard !steps.isEmpty else { throw UtilityError("Empty workflow") }
    let processes = try steps.map { step -> Process in
        guard let executable = step.first, executable.hasPrefix("/"),
              !step.contains(where: { $0.utf8.contains(0) }) else { throw UtilityError("Invalid workflow step") }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = Array(step.dropFirst())
        return process
    }
    let pipes = steps.dropFirst().map { _ in Pipe() }
    for (index, pipe) in pipes.enumerated() {
        processes[index].standardOutput = pipe.fileHandleForWriting
        processes[index + 1].standardInput = pipe.fileHandleForReading
    }

    // The host owns this runner. Stop every stage if the host cancels or times out.
    let signals = [SIGTERM, SIGINT].map { number -> DispatchSourceSignal in
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
        source.setEventHandler {
            for process in processes where process.isRunning { kill(process.processIdentifier, SIGKILL) }
            exit(128 + number)
        }
        source.resume()
        return source
    }
    defer { signals.forEach { $0.cancel() } }
    do {
        for (index, process) in processes.enumerated() {
            try process.run()
            if index > 0 { try pipes[index - 1].fileHandleForReading.close() }
            if index < pipes.count { try pipes[index].fileHandleForWriting.close() }
        }
    } catch {
        for process in processes where process.isRunning { kill(process.processIdentifier, SIGKILL) }
        throw error
    }
    // Preserve pipefail semantics, including failures before a successful final stage.
    var status: Int32 = 0
    for process in processes {
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            status = process.terminationStatus + (process.terminationReason == .uncaughtSignal ? 128 : 0)
        }
    }
    return status
}
