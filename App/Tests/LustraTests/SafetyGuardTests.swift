import XCTest
@testable import Lustra

/// Le garde-fou est la piece la plus importante de Lustra: chaque regle a son test.
final class SafetyGuardTests: XCTestCase {
    private let home = Paths.home

    func testEssentialFoldersAreRefused() {
        let essentials = ["", "Library", "Library/Caches", "Library/Application Support", "Documents", "Desktop",
                          "Downloads", "Pictures", ".Trash", "Library/Keychains", "Library/Mobile Documents"]
        for name in essentials {
            let url = name.isEmpty ? home : home.appendingPathComponent(name)
            XCTAssertFalse(SafetyGuard.canRemove(url), "\(name) ne doit jamais etre supprimable")
        }
    }

    func testKeychainsAndICloudAreRefusedAtAnyDepth() {
        XCTAssertFalse(SafetyGuard.canRemove(home.appendingPathComponent("Library/Keychains/login.keychain-db")))
        XCTAssertFalse(SafetyGuard.canRemove(home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/a.txt")))
    }

    func testCacheContentIsAllowed() {
        XCTAssertTrue(SafetyGuard.canRemove(home.appendingPathComponent("Library/Caches/com.example.app")))
        XCTAssertTrue(SafetyGuard.canRemove(home.appendingPathComponent("Library/Logs/com.example.app")))
    }

    func testShallowHomePathsAreRefused() {
        // Profondeur < 4 (ex. ~/Documents/x a la profondeur 4 mais ~/x a la profondeur 3).
        XCTAssertFalse(SafetyGuard.canRemove(home.appendingPathComponent("unfichier")))
    }

    func testSystemPathsAreRefused() {
        for path in ["/", "/System/Library", "/usr/bin/ls", "/etc/hosts", "/Library", "/Applications",
                     "/Library/Application Support", "/Library/LaunchDaemons", "/Users/Shared/x"] {
            XCTAssertFalse(SafetyGuard.canRemove(URL(fileURLWithPath: path), allowOutsideHome: true), path)
        }
    }

    func testOutsideHomeNeedsExplicitPermission() {
        let url = URL(fileURLWithPath: "/Library/Application Support/com.example.app")
        XCTAssertFalse(SafetyGuard.canRemove(url))
        XCTAssertTrue(SafetyGuard.canRemove(url, allowOutsideHome: true))
    }

    func testDotDotIsNotABypass() {
        let url = URL(fileURLWithPath: home.path + "/Library/Caches/../../Documents")
        XCTAssertFalse(SafetyGuard.canRemove(url))
    }

    func testSymlinkDetourIsRefused() throws {
        let link = home.appendingPathComponent("Library/Caches/lustra-test-link-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/"))
        defer { try? FileManager.default.removeItem(at: link) }
        XCTAssertFalse(SafetyGuard.canRemove(link.appendingPathComponent("etc/hosts")))
        XCTAssertFalse(SafetyGuard.canRemove(link.appendingPathComponent("System")))
    }

    func testProtectedZoneMatching() {
        let list = ["/Users/x/Library/Caches/com.example.keep"]
        XCTAssertTrue(SafetyGuard.isExcluded("/Users/x/Library/Caches/com.example.keep", in: list))
        XCTAssertTrue(SafetyGuard.isExcluded("/Users/x/Library/Caches/com.example.keep/a/b", in: list))
        XCTAssertFalse(SafetyGuard.isExcluded("/Users/x/Library/Caches/com.example.keeper", in: list))
        XCTAssertFalse(SafetyGuard.isExcluded("/Users/x/Library/Caches", in: list))
    }

    func testProtectedZoneBlocksRemoval() {
        let key = SafetyGuard.exclusionsKey
        let saved = UserDefaults.standard.stringArray(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        let kept = home.appendingPathComponent("Library/Caches/com.example.keep")
        UserDefaults.standard.set([kept.path], forKey: key)
        XCTAssertFalse(SafetyGuard.canRemove(kept.appendingPathComponent("a")))
        XCTAssertTrue(SafetyGuard.canRemove(home.appendingPathComponent("Library/Caches/com.example.keeper")))
    }
}

final class ShellTests: XCTestCase {
    func testQuoteEscapesSingleQuotes() {
        XCTAssertEqual(Shell.quote("abc"), "'abc'")
        XCTAssertEqual(Shell.quote("l'app"), "'l'\\''app'")
        XCTAssertEqual(Shell.quote("a; rm -rf /"), "'a; rm -rf /'")
    }

    func testQuotedPathSurvivesTheShell() async {
        let tricky = "Mon app's $(echo pwned) `id` ; \"x\""
        let (code, out) = await Shell.run("/bin/sh", ["-c", "printf %s \(Shell.quote(tricky))"])
        XCTAssertEqual(code, 0)
        XCTAssertEqual(out, tricky)
    }
}

final class AdminTrashTests: XCTestCase {
    private let trash = URL(fileURLWithPath: "/Users/x/.Trash")

    func testTrashNameKeepsExtension() {
        let url = URL(fileURLWithPath: "/Applications/Foo.app")
        XCTAssertEqual(AdminTrash.trashName(for: url, in: trash, stamp: 42, index: 0).lastPathComponent, "Foo 42-0.app")
    }

    func testTrashNameWithoutExtension() {
        let url = URL(fileURLWithPath: "/Library/PrivilegedHelperTools/helper")
        XCTAssertEqual(AdminTrash.trashName(for: url, in: trash, stamp: 42, index: 3).lastPathComponent, "helper 42-3")
    }

    func testSameNameInOneBatchNeverCollides() {
        // Un agent et un service du meme nom partaient avant au meme endroit et le second ecrasait le premier.
        let a = URL(fileURLWithPath: "/Library/LaunchAgents/com.example.plist")
        let b = URL(fileURLWithPath: "/Library/LaunchDaemons/com.example.plist")
        XCTAssertNotEqual(AdminTrash.trashName(for: a, in: trash, stamp: 1, index: 0),
                          AdminTrash.trashName(for: b, in: trash, stamp: 1, index: 1))
    }
}
