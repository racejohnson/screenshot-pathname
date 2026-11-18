import CoreGraphics
import Testing
@testable import ScreenshotPathname

@Suite struct PointerTests {
    func quartz(_ x: CGFloat, _ y: CGFloat, height: CGFloat = 1080) -> CGPoint {
        AppModel.quartzPoint(fromCocoa: CGPoint(x: x, y: y), primaryScreenHeight: height)
    }

    @Test func bottomLeftBecomesTopLeftPlusHeight() {
        #expect(quartz(0, 0) == CGPoint(x: 0, y: 1080))
    }

    @Test func topLeftBecomesOrigin() {
        #expect(quartz(0, 1080) == CGPoint(x: 0, y: 0))
    }

    @Test func keepsX() {
        #expect(quartz(812.5, 300) == CGPoint(x: 812.5, y: 780))
    }

    @Test func screenAbovePrimaryIsNegative() {
        #expect(quartz(100, 1500) == CGPoint(x: 100, y: -420))
    }

    @Test func screenBelowPrimaryIsPastItsHeight() {
        #expect(quartz(-200, -400) == CGPoint(x: -200, y: 1480))
    }
}
