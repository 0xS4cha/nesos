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

    private let some = ["0.19.0", "0.20.0", "0.20.0", "0.21.0"].enumerated().map { index, version in
        Novelty(scene: [.search, .shelf, .copies, .profiles][index], version: version, title: "", text: "", page: nil)
    }

    private func unseen(_ seen: String, _ current: String, isNewUser: Bool = false) -> [String] {
        Novelty.unseen(since: seen, in: current, isNewUser: isNewUser, among: some).map(\.version)
    }

    @Test func newsAreThoseSinceTheLastVersionSeen() {
        #expect(unseen("0.19.0", "0.20.0") == ["0.20.0", "0.20.0"])
        #expect(unseen("0.9.0", "0.20.1") == ["0.19.0", "0.20.0", "0.20.0"], "0.9 comes before 0.19")
        #expect(unseen("0.20.0", "0.20.1").isEmpty && unseen("0.21.0", "0.20.0").isEmpty)
    }

    @Test func aNewUserHasTheWelcomeWindowInstead() {
        #expect(unseen("", "0.20.0", isNewUser: true).isEmpty)
        #expect(unseen("", "0.20.0").count == 3, "someone who used a version without news")
    }

    @Test func theLastNewsCanBeSeenAgain() {
        #expect(Novelty.latest(in: "0.20.3", among: some).map(\.version) == ["0.20.0", "0.20.0"])
        #expect(Novelty.latest(in: "0.18.0", among: some).isEmpty)
        #expect(Set(Novelty.all.map(\.id)).count == Novelty.all.count)
    }
}
