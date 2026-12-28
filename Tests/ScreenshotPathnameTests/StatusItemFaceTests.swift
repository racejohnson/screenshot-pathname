import AppKit
import Testing
@testable import ScreenshotPathname

@Suite struct StatusItemFaceTests {
    func face(copied: Bool = false, missed: Bool = false, autoCopy: Bool = true) -> StatusItemController.Face {
        StatusItemController.face(copied: copied, missed: missed, autoCopy: autoCopy)
    }

    @Test func optionClickAcceptsEitherSourceOfModifiers() {
        #expect(StatusItemController.copiesFrontFile(event: .leftMouseDown, modifiers: .option, held: []))
        #expect(StatusItemController.copiesFrontFile(event: .leftMouseDown, modifiers: [], held: .option))
        #expect(!StatusItemController.copiesFrontFile(event: .leftMouseDown, modifiers: [], held: []))
    }

    @Test func otherPressesOpenThePanelEvenWhenOptionIsHeld() {
        for event: NSEvent.EventType? in [nil, .keyDown, .rightMouseDown] {
            #expect(!StatusItemController.copiesFrontFile(event: event, modifiers: .option, held: .option))
        }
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
