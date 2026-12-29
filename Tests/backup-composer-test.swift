import Foundation

struct Preferences {
    var snippetsFolder: String?
    var notesFolder: String?
}

struct Library { var directory: URL }

extension Library {
    var snippetsDirectory: URL { directory }
    var notesDirectory: URL { directory }
}

struct LearningStub {
    var visits: [String] = []
    var records: [String] = []
    var entries: [String] = []
}

/// Only what `BackupComposer.plan` reads; the libraries behind it are the shipped ones.
@MainActor
struct AppCore {
    var settings = Preferences()
    let clipboardStore: ClipboardStore
    var snippetsStore: Library
    var notesStore: Library
    let launcherRanking = LearningStub()
    let frequentEmoji = LearningStub()
    let calcHistory = LearningStub()
    var settingsFailure: CocoaError?
}

struct SettingsBackup {
    @MainActor static func gather(from core: AppCore) throws -> SettingsBackup {
        if let failure = core.settingsFailure { throw failure }
        return SettingsBackup()
    }

    func encoded() throws -> Data { Data("{}".utf8) }
}

/// A backup that skipped something it was asked to carry must fail, never report success.
@main
@MainActor
struct BackupComposerTest {
    static var failures = 0

    static func check(_ description: String, _ condition: Bool) {
        print("\(condition ? "PASS" : "FAIL")  \(description)")
        if !condition { failures += 1 }
    }

    static func main() throws {
        try unreadableSourcesFail()
        try emptyLibrariesExport()
        try everyMarkdownNoteTravels()
        try unavailableClipsAreCounted()

        print(failures == 0 ? "\nALL PASSED" : "\n\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    static func withScratch(_ body: (AppCore, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "backup-composer-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try body(
            AppCore(
                clipboardStore: ClipboardStore(directory: root.appending(path: "Clipboard")),
                snippetsStore: Library(directory: root.appending(path: "Snippets")),
                notesStore: Library(directory: root.appending(path: "Notes"))), root)
    }

    static func export(
        _ categories: Set<BackupCategory>, from core: AppCore, to root: URL
    ) throws -> (BackupComposer.Result, BackupBundle) {
        let bundle = BackupBundle(root: root.appending(path: "staging-\(UUID().uuidString)"))
        return (try BackupComposer.write(BackupComposer.plan(categories, from: core), into: bundle), bundle)
    }

    static func fails(_ categories: Set<BackupCategory>, from core: AppCore, in root: URL) -> Bool {
        (try? export(categories, from: core, to: root)) == nil
    }

    static func unreadableSourcesFail() throws {
        try withScratch { core, root in
            var core = core
            core.settings.notesFolder = core.notesStore.directory.path
            check("a chosen notes folder that is gone fails", fails([.notes], from: core, in: root))
            core.settings.snippetsFolder = core.snippetsStore.directory.path
            check("a chosen snippets folder that is gone fails", fails([.snippets], from: core, in: root))

            core.settings = Preferences()
            try Data().write(to: core.notesStore.directory)
            check("a folder that can't be listed fails", fails([.notes], from: core, in: root))

            core.settingsFailure = CocoaError(.fileReadUnknown)
            check("settings that can't be gathered fail", fails([.configuration], from: core, in: root))

            core.clipboardStore.close()
            try Data("broken".utf8).write(to: core.clipboardStore.dbURL)
            check("a history that can't be read fails", fails([.clipboard], from: core, in: root))
        }
    }

    static func emptyLibrariesExport() throws {
        try withScratch { core, root in
            let (result, _) = try export(BackupCategory.all, from: core, to: root)
            check(
                "unused default folders and an empty history export as empty",
                result.manifest.categories == BackupCategory.all && result.manifest.count(.notes) == 0
                    && result.manifest.count(.snippets) == 0 && result.manifest.count(.clipboard) == 0)
            check(
                "an export never creates the notes folder",
                !FileManager.default.fileExists(atPath: core.notesStore.directory.path))
        }
    }

    static func everyMarkdownNoteTravels() throws {
        try withScratch { core, root in
            let folder = core.notesStore.directory
            let library = NotesRepository(notesDirectory: folder)
            let image = try library.saveImage(Data("png".utf8))
            let photo = try library.create(title: "Photo")
            try library.save(id: photo.id, source: "![](\(image.destination))")
            for name in ["Upper.MD", "Path\\Example.md", ".hidden.md", "other.txt"] {
                try Data(name.utf8).write(to: folder.appending(path: name))
            }
            try FileManager.default.createDirectory(
                at: folder.appending(path: "Folder.md"), withIntermediateDirectories: true)
            let target = root.appending(path: "target.txt")
            try Data("linked".utf8).write(to: target)
            try FileManager.default.createSymbolicLink(
                at: folder.appending(path: "Linked.md"), withDestinationURL: target)

            let (result, bundle) = try export([.notes], from: core, to: root)
            let documents = bundle.documents(in: bundle.notesDirectory)
            check(
                "every visible Markdown file travels, whatever its name",
                documents.map(\.name) == ["Linked.md", "Path\\Example.md", "Photo.md", "Upper.MD"]
                    && result.manifest.count(.notes) == 4)
            check("a linked note travels as its contents", documents.first?.contents == "linked")
            check(
                "a note's photo travels with it",
                try Data(contentsOf: image.fileURL(in: bundle.notesDirectory)) == Data("png".utf8))
        }
    }

    static func unavailableClipsAreCounted() throws {
        try withScratch { core, root in
            let kept = root.appending(path: "kept.txt")
            try Data().write(to: kept)
            core.clipboardStore.addFiles([kept.path], sourceBundleID: nil)
            core.clipboardStore.addFiles([root.appending(path: "gone.txt").path], sourceBundleID: nil)
            let (result, _) = try export([.clipboard], from: core, to: root)
            check(
                "a clip whose file is gone is counted, not dropped silently",
                result.unavailableClips == 1 && result.manifest.count(.clipboard) == 1)
        }
    }
}
