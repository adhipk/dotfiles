import Foundation

public enum CommandWorkflow {
    static var directories: [String] {
        [NSHomeDirectory() + "/bin", "/opt/homebrew/bin", "/usr/local/bin"] +
        (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin").components(separatedBy: ":").filter { $0.hasPrefix("/") }
    }

    public static func discover(in directory: String = NSHomeDirectory() + "/bin") -> [String] {
        let fm = FileManager.default
        return ((try? fm.contentsOfDirectory(atPath: directory)) ?? []).map { directory + "/" + $0 }
            .filter(isCommand).sorted()
    }

    static func isCommand(_ path: String) -> Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &directory)
            && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
    }

    public static func connect(_ id: String, steps: [[String]], lifecycle: UtilityLifecycle) async throws {
        guard UtilityManifest.validID(id), !steps.isEmpty else { throw UtilityError("Use a lowercase workflow ID and at least one command.") }
        let commands = try steps.map { step -> String in
            guard let name = step.first, !name.isEmpty else { throw UtilityError("Missing command") }
            let candidates = name.contains("/") ? [URL(fileURLWithPath: name).standardizedFileURL.path] : directories.map { $0 + "/" + name }
            guard let path = candidates.first(where: isCommand) else { throw UtilityError("Executable not found: " + name) }
            return ([path] + Array(step.dropFirst())).map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = folder.appendingPathComponent("workflow")
        try ("#!/bin/bash\nset -o pipefail\n" + commands.joined(separator: " | ") + "\n").write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        let manifest: [String: Any] = ["schemaVersion": 1, "id": id, "name": id, "version": "1.0.0",
            "summary": commands.joined(separator: " | "), "commands": [["id": "run", "title": "Run workflow", "invocation": ["executable": "workflow"]]]]
        try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appendingPathComponent("extension.json"))
        try await lifecycle.install(from: folder)
        try await lifecycle.enable(id, true)
    }
}
