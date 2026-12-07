import Foundation
import Security

// MARK: - Signature de code

/// Lecture de la signature d'un programme ou d'une app (sans verifier chaque ressource: rapide).
enum CodeSignature {
    enum State: Hashable {
        case apple, developer(String), adhoc, unsigned, invalid

        var label: String {
            switch self {
            case .apple: "Apple"
            case .developer(let team): "Développeur \(team)"
            case .adhoc: "Signature locale"
            case .unsigned: "Non signé"
            case .invalid: "Signature invalide"
            }
        }
    }

    private static let flags = SecCSFlags(rawValue: kSecCSDoNotValidateResources)

    static func check(_ url: URL) -> State {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return .unsigned }
        let status = SecStaticCodeCheckValidity(code, flags, nil)
        if status == errSecCSUnsigned { return .unsigned }
        guard status == errSecSuccess else { return .invalid }
        if satisfies(code, "anchor apple") { return .apple }
        var info: CFDictionary?
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        if let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String { return .developer(team) }
        return .adhoc
    }

    /// Notarisee par Apple (ou issue de l'App Store).
    static func isNotarized(_ url: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return false }
        return satisfies(code, "notarized") || satisfies(code, "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.9]")
    }

    private static func satisfies(_ code: SecStaticCode, _ requirement: String) -> Bool {
        var req: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &req) == errSecSuccess, let req else { return false }
        return SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess
    }
}

// MARK: - Bilan de securite

struct SecurityCheck: Identifiable {
    enum Status { case ok, warning, info }
    let id: String
    let title: String
    let detail: String
    let status: Status
    let icon: String
    var link: SystemLinks?
}

enum SecurityAudit {
    static func run() async -> [SecurityCheck] {
        async let sip = Shell.run("/usr/bin/csrutil", ["status"])
        async let gatekeeper = Shell.run("/usr/sbin/spctl", ["--status"])
        async let fileVault = Shell.run("/usr/bin/fdesetup", ["status"])
        async let firewall = Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"])
        async let stealth = Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getstealthmode"])

        var checks: [SecurityCheck] = []
        let sipOn = await sip.1.contains("enabled.")
        checks.append(SecurityCheck(id: "sip", title: "Protection de l'intégrité du système",
                                    detail: sipOn ? "Les fichiers de macOS ne peuvent pas être modifiés, même avec le mot de passe administrateur."
                                        : "Désactivée: un logiciel malveillant pourrait modifier macOS. Se réactive depuis le mode de récupération (csrutil enable).",
                                    status: sipOn ? .ok : .warning, icon: "lock.shield"))
        let gkOn = await gatekeeper.1.contains("assessments enabled")
        checks.append(SecurityCheck(id: "gatekeeper", title: "Gatekeeper",
                                    detail: gkOn ? "Seules les apps vérifiées peuvent s'ouvrir sans avertissement."
                                        : "Désactivé: n'importe quelle app peut s'ouvrir sans contrôle.",
                                    status: gkOn ? .ok : .warning, icon: "checkmark.seal", link: gkOn ? nil : .privacy))
        let fvOn = await fileVault.1.contains("FileVault is On")
        checks.append(SecurityCheck(id: "filevault", title: "FileVault",
                                    detail: fvOn ? "Le disque est chiffré: vos données sont illisibles sans votre mot de passe."
                                        : "Disque non chiffré: en cas de vol, vos fichiers sont lisibles.",
                                    status: fvOn ? .ok : .warning, icon: "externaldrive.badge.checkmark", link: fvOn ? nil : .fileVault))
        let fwOn = await firewall.1.contains("enabled")
        checks.append(SecurityCheck(id: "firewall", title: "Coupe-feu",
                                    detail: fwOn ? "Les connexions entrantes non autorisées sont bloquées."
                                        : "Désactivé: recommandé surtout sur les réseaux Wi-Fi publics.",
                                    status: fwOn ? .ok : .warning, icon: "flame", link: fwOn ? nil : .firewall))
        if fwOn {
            let stealthOn = await stealth.1.contains("is on")
            checks.append(SecurityCheck(id: "stealth", title: "Mode furtif",
                                        detail: stealthOn ? "Le Mac ne répond pas aux sondes réseau (ping)."
                                            : "Optionnel: rend le Mac invisible aux sondes sur les réseaux publics.",
                                        status: stealthOn ? .ok : .info, icon: "eye.slash", link: stealthOn ? nil : .firewall))
        }

        let updates = NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.SoftwareUpdate.plist") as? [String: Any] ?? [:]
        // Une cle absente vaut "active" (reglage par defaut de macOS).
        let critical = updates["CriticalUpdateInstall"] as? Bool ?? true
        let config = updates["ConfigDataInstall"] as? Bool ?? true
        let autoOK = critical && config
        checks.append(SecurityCheck(id: "autoupdate", title: "Réponses de sécurité automatiques",
                                    detail: autoOK ? "Les correctifs de sécurité et XProtect s'installent tout seuls."
                                        : "Les correctifs de sécurité ne s'installent pas automatiquement.",
                                    status: autoOK ? .ok : .warning, icon: "arrow.down.app", link: autoOK ? nil : .softwareUpdate))

        let os = ProcessInfo.processInfo.operatingSystemVersion
        let xprotect = (NSDictionary(contentsOfFile: "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist")?["CFBundleShortVersionString"] as? String) ?? "?"
        checks.append(SecurityCheck(id: "version", title: "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
                                    detail: "Antivirus intégré XProtect: version \(xprotect). Vérifiez les mises à jour dans la page Mises à jour.",
                                    status: .info, icon: "applelogo"))
        return checks
    }
}

// MARK: - Elements lances automatiquement

struct LaunchItem: Identifiable, Hashable {
    enum Scope: String { case user = "Utilisateur", global = "Tous les utilisateurs", daemon = "Système" }
    enum Risk: Int, Comparable {
        case none, low, medium, high
        static func < (a: Risk, b: Risk) -> Bool { a.rawValue < b.rawValue }
    }

    let plist: URL
    let label: String
    let program: String?
    let arguments: [String]
    let scope: Scope
    let loaded: Bool
    var signature: CodeSignature.State?
    var risk: Risk = .none
    var reasons: [String] = []
    var id: URL { plist }

    var programMissing: Bool {
        guard let program, program.hasPrefix("/") else { return false }
        return !FileManager.default.fileExists(atPath: program)
    }
}

enum LaunchItems {
    static let interpreters: Set<String> = ["sh", "bash", "zsh", "dash", "python", "python3", "perl", "ruby", "osascript", "node", "env"]

    static func scan(loaded: Set<String>) -> [LaunchItem] {
        let dirs: [(URL, LaunchItem.Scope)] = [
            (Paths.lib("LaunchAgents"), .user),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .global),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .daemon),
        ]
        var result: [LaunchItem] = []
        for (dir, scope) in dirs {
            for url in FileOps.children(dir) where url.pathExtension == "plist" {
                let dict = NSDictionary(contentsOf: url) as? [String: Any] ?? [:]
                let label = dict["Label"] as? String ?? url.deletingPathExtension().lastPathComponent
                let args = dict["ProgramArguments"] as? [String] ?? []
                let program = dict["Program"] as? String ?? args.first
                var item = LaunchItem(plist: url, label: label, program: program, arguments: args, scope: scope, loaded: loaded.contains(label))
                assess(&item)
                result.append(item)
            }
        }
        return result.sorted { ($1.risk, $0.label) < ($0.risk, $1.label) }
    }

    /// Heuristiques prudentes: on signale "a verifier", on n'accuse pas.
    static func assess(_ item: inout LaunchItem) {
        var risk = LaunchItem.Risk.none
        var reasons: [String] = []
        func flag(_ level: LaunchItem.Risk, _ reason: String) {
            risk = max(risk, level)
            reasons.append(reason)
        }

        if item.plist.lastPathComponent.hasPrefix(".") { flag(.high, "Fichier de démarrage caché") }
        guard let program = item.program else { item.risk = risk; item.reasons = reasons; return }

        let suspiciousDirs = ["/tmp/", "/private/tmp/", "/var/tmp/", "/private/var/tmp/", "/Users/Shared/"]
        if suspiciousDirs.contains(where: program.hasPrefix) { flag(.high, "Programme dans un dossier temporaire ou partagé") }
        if program.split(separator: "/").dropLast().contains(where: { $0.hasPrefix(".") }) { flag(.high, "Programme dans un dossier caché") }

        let tool = (program as NSString).lastPathComponent
        if interpreters.contains(tool) || tool.hasPrefix("python") {
            let joined = item.arguments.joined(separator: " ").lowercased()
            if ["curl ", "wget ", "base64", "http://", "https://", "| sh", "|sh", "eval "].contains(where: joined.contains) {
                flag(.high, "Script qui télécharge ou décode du code au démarrage")
            } else {
                flag(.low, "Script (\(tool))")
            }
        } else if item.programMissing {
            flag(.low, "Programme introuvable: reste d'une app supprimée")
        } else if program.hasPrefix("/") {
            let state = CodeSignature.check(URL(fileURLWithPath: program))
            item.signature = state
            switch state {
            case .unsigned: flag(.medium, "Programme non signé")
            case .invalid: flag(.high, "Signature invalide ou modifiée")
            case .adhoc: flag(.low, "Signature locale, sans développeur identifié")
            case .apple, .developer: break
            }
        }
        item.risk = risk
        item.reasons = reasons
    }

    static func loadedLabels() async -> Set<String> {
        let (_, listing) = await Shell.run("/bin/launchctl", ["list"])
        return Set(listing.split(separator: "\n").compactMap { $0.split(separator: "\t").last.map(String.init) })
    }

    /// Arrete le service puis met son fichier a la corbeille. Renvoie un message d'erreur, ou nil.
    static func remove(_ item: LaunchItem) async -> String? {
        if item.scope == .user {
            await Shell.run("/bin/launchctl", ["bootout", "gui/\(getuid())", item.plist.path])
            let outcome = FileOps.remove([(item.plist, 0)], mode: .trash)
            if let failure = outcome.failures.first { return failure }
        } else {
            let result = await AdminTrash.move([item.plist], prompt: "Lustra veut supprimer le service \(item.label).")
            if result.cancelled { return nil }
            if let failure = result.failures.first { return failure }
        }
        History.record(kind: "Démarrage: \(item.label)", items: 1, bytes: 0)
        return nil
    }
}

// MARK: - Apps a verifier

struct AppTrust: Identifiable, Hashable {
    let app: InstalledApp
    let signature: CodeSignature.State
    let notarized: Bool
    var id: URL { app.url }

    var problem: String? {
        switch signature {
        case .invalid: "Signature invalide: l'app a peut-être été modifiée"
        case .unsigned: "Non signée: origine inconnue"
        case .adhoc: "Signature locale, pas de développeur identifié"
        case .apple: nil
        case .developer: notarized || app.fromAppStore ? nil : "Non notarisée par Apple"
        }
    }
}

enum AppTrustScanner {
    static func scan(_ apps: [InstalledApp]) async -> [AppTrust] {
        let own = Bundle.main.bundleIdentifier
        return await withTaskGroup(of: AppTrust?.self) { group in
            for app in apps where app.bundleID != own {
                group.addTask {
                    let state = CodeSignature.check(app.url)
                    let notarized: Bool
                    if case .developer = state { notarized = CodeSignature.isNotarized(app.url) } else { notarized = false }
                    return AppTrust(app: app, signature: state, notarized: notarized)
                }
            }
            var result: [AppTrust] = []
            for await trust in group { if let trust, trust.problem != nil { result.append(trust) } }
            return result.sorted { $0.app.name.localizedCaseInsensitiveCompare($1.app.name) == .orderedAscending }
        }
    }
}
