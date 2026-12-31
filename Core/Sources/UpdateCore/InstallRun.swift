/// Reihenfolge beim Installieren aller Updates: erst Homebrew, dann einzelne Apps, zuletzt Appmeister.
@MainActor public enum InstallRun {
    public enum Outcome: Sendable { case installed, failed }

    /// Eine übersprungene oder fehlgeschlagene App hält die übrigen nicht auf. Appmeister startet nach dem eigenen Update neu.
    /// Damit die Meldungen dabei nicht verloren gehen, bleibt dieses Update nach einem Fehler aus (`postponeOwn`).
    public static func run(packages: () async -> [Outcome], apps: [String], update: (String) async -> Outcome,
                           own: (() async -> Void)?, postponeOwn: () -> Void) async {
        var outcomes = await packages()
        for app in apps { outcomes.append(await update(app)) }
        guard let own else { return }
        if outcomes.contains(.failed) { postponeOwn() } else { await own() }
    }
}
