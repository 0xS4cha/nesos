@testable import FeatureUpdates
import Foundation
import Testing

struct UpdatesTests {
    @Test func highlightsComeFromTheNewSection() {
        let notes = """
        ## Install
        - Open the disk image
        ## New
        - **One-click updates**: no more disk image
        - Builds
        - Widgets
        - A fourth one
        """
        #expect(Release.highlights(of: notes) == ["One-click updates: no more disk image", "Builds", "Widgets"])
    }

    @Test func notesWithoutSectionsStillWork() {
        #expect(Release.highlights(of: "- Only fixes") == ["Only fixes"])
        #expect(Release.highlights(of: "").isEmpty)
    }

    @Test func noticesWhenTheAppIsReplaced() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("old".utf8).write(to: file)
        let stamp = FileStamp(file)
        #expect(stamp != nil)
        #expect(!FileStamp.isReplaced(file, since: stamp))
        #expect(!FileStamp.isReplaced(file, since: nil))

        try Data("new".utf8).write(to: file, options: .atomic)
        #expect(FileStamp.isReplaced(file, since: stamp))
        try FileManager.default.removeItem(at: file)
        #expect(!FileStamp.isReplaced(file, since: stamp))
    }
}
