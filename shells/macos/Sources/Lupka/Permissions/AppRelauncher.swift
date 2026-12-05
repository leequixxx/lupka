import Foundation

struct AppRelauncher {
    func schedule(
        appURL: URL,
        currentProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier
    ) throws {
        let process = Self.makeProcess(
            appURL: appURL,
            currentProcessIdentifier: currentProcessIdentifier
        )
        try process.run()
    }

    static func makeProcess(appURL: URL, currentProcessIdentifier: pid_t) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c",
            "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open -n \"$2\"",
            "lupka-relaunch",
            String(currentProcessIdentifier),
            appURL.path,
        ]
        return process
    }
}
