import Testing
@testable import ScreenshotPathname

@Suite struct StatusItemFaceTests {
    func face(copied: Bool = false, missed: Bool = false, autoCopy: Bool = true) -> StatusItemController.Face {
        StatusItemController.face(copied: copied, missed: missed, autoCopy: autoCopy)
    }

    @Test func copyWinsOverEverything() {
        #expect(face(copied: true) == .copied)
        #expect(face(copied: true, autoCopy: false) == .copied)
        #expect(face(copied: true, missed: true) == .copied)
        #expect(face(copied: true, missed: true, autoCopy: false) == .copied)
    }

    @Test func missWinsOverOnAndPaused() {
        #expect(face(missed: true) == .missed)
        #expect(face(missed: true, autoCopy: false) == .missed)
    }

    @Test func otherwiseFollowsAutoCopy() {
        #expect(face(autoCopy: true) == .on)
        #expect(face(autoCopy: false) == .paused)
    }
}
