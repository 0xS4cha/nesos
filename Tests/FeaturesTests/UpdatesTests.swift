@testable import FeatureUpdates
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
}
