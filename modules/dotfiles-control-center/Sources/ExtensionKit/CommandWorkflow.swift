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
        let commands = try steps.map { step -> [String] in
            guard let name = step.first, !name.isEmpty else { throw UtilityError("Missing command") }
            let candidates = name.contains("/") ? [URL(fileURLWithPath: name).standardizedFileURL.path] : directories.map { $0 + "/" + name }
            guard let path = candidates.first(where: isCommand) else { throw UtilityError("Executable not found: " + name) }
            guard !step.contains(where: { $0.utf8.contains(0) }) else { throw UtilityError("Invalid command argument") }
            return [path] + step.dropFirst()
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        // Keep the package executable self-contained, including after the host moves.
        let runner = lifecycle.services.supervisor
        try FileManager.default.copyItem(at: runner, to: folder.appendingPathComponent("workflow"))
        try JSONEncoder().encode(commands).write(to: folder.appendingPathComponent("steps.json"))
        let summary = commands.map { $0.joined(separator: " ") }.joined(separator: " | ")
        let manifest: [String: Any] = ["schemaVersion": 1, "id": id, "name": id, "version": "1.0.0",
            "summary": summary, "commands": [["id": "run", "title": "Run workflow", "invocation": ["executable": "workflow", "arguments": ["--workflow"]]]]]
        try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appendingPathComponent("extension.json"))
        try await lifecycle.install(from: folder)
        try await lifecycle.enable(id, true)
    }
}
