import CoreGraphics
import Testing
@testable import ScreenshotPathname

@Suite struct OptionClickTapTests {
    func drag(_ dx: CGFloat, _ dy: CGFloat) -> Bool {
        let start = CGPoint(x: 100, y: 200)
        return OptionClickTap.isDrag(from: start, to: CGPoint(x: start.x + dx, y: start.y + dy))
    }

    @Test func optionAloneIsAnOptionClick() {
        #expect(OptionClickTap.isOptionClick(.maskAlternate))
    }

    @Test func ignoresCapsLockFnAndNumericPad() {
        #expect(OptionClickTap.isOptionClick([.maskAlternate, .maskAlphaShift]))
        #expect(OptionClickTap.isOptionClick([.maskAlternate, .maskSecondaryFn]))
        #expect(OptionClickTap.isOptionClick([.maskAlternate, .maskNumericPad]))
        #expect(OptionClickTap.isOptionClick([.maskAlternate, .maskAlphaShift, .maskSecondaryFn, .maskNumericPad]))
    }

    @Test func otherModifiersWithOptionAreNot() {
        #expect(!OptionClickTap.isOptionClick([.maskAlternate, .maskCommand]))
        #expect(!OptionClickTap.isOptionClick([.maskAlternate, .maskControl]))
        #expect(!OptionClickTap.isOptionClick([.maskAlternate, .maskShift]))
    }

    @Test func noModifiersIsNot() {
        #expect(!OptionClickTap.isOptionClick([]))
        #expect(!OptionClickTap.isOptionClick(.maskAlphaShift))
        #expect(!OptionClickTap.isOptionClick(.maskCommand))
    }

    @Test func smallMovementIsNotADrag() {
        #expect(!drag(0, 0))
        #expect(!drag(4, 0))
        #expect(!drag(0, -4))
        #expect(!drag(2.8, 2.8))
        #expect(!drag(-2.8, -2.8))
    }

    @Test func largerMovementIsADrag() {
        #expect(drag(4.1, 0))
        #expect(drag(0, -5))
        #expect(drag(3, 3))
        #expect(drag(-3, 3))
    }
}
