import Testing
@testable import UpdateCore

@MainActor struct InstallRunTests {
    /// Protokoll eines Laufs. `failing` nennt, was fehlschlägt.
    private func log(packages: [String] = ["brew"], apps: [String] = ["A", "B"], own: Bool = true, failing: Set<String> = []) async -> [String] {
        var log: [String] = []
        await InstallRun.run(packages: {
            log += packages
            await Task.yield()
            return packages.map { failing.contains($0) ? .failed : .installed }
        }, apps: apps, update: { app in
            await Task.yield()
            log.append(app)
            return failing.contains(app) ? .failed : .installed
        }, own: own ? { log.append("Appmeister") } : nil, postponeOwn: { log.append("verschoben") })
        return log
    }

    @Test func ownUpdateComesLast() async {
        #expect(await log() == ["brew", "A", "B", "Appmeister"])
    }

    @Test func failedAppDoesNotStopOthersButPostponesOwnUpdate() async {
        #expect(await log(failing: ["A"]) == ["brew", "A", "B", "verschoben"])
    }

    @Test func failedPackagePostponesOwnUpdate() async {
        #expect(await log(failing: ["brew"]) == ["brew", "A", "B", "verschoben"])
    }

    @Test func withoutOwnUpdateNothingIsPostponed() async {
        #expect(await log(own: false, failing: ["B"]) == ["brew", "A", "B"])
    }

    @Test func ownUpdateAlone() async {
        #expect(await log(packages: [], apps: []) == ["Appmeister"])
    }
}
