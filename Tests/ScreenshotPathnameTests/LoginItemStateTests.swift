import ServiceManagement
import SwiftUI
import Testing
@testable import ScreenshotPathname

struct LoginItemStateTests {
    @Test func waitingForApprovalIsStillRegistered() {
        let state = LoginItemState.read(.requiresApproval, requested: true)
        #expect(state == .needsApproval)
        #expect(state.isRegistered)
        #expect(state.message != nil)
        #expect(!state.wasRemoved(.requiresApproval))
        #expect(!state.wasRemoved(.notFound))
        #expect(state.wasRemoved(.notRegistered))
        #expect(LoginItemState.read(.enabled, requested: true) == .on)
    }

    @Test func removalOnlyOverridesARegistrationWeSaw() {
        #expect(LoginItemState.on.wasRemoved(.notRegistered))
        #expect(!LoginItemState.off.wasRemoved(.notRegistered))
        #expect(!LoginItemState.addFailed.wasRemoved(.notRegistered))
        #expect(LoginItemState.read(.notRegistered, requested: false) == .off)
        #expect(LoginItemState.read(.notFound, requested: false) == .off)
        #expect(LoginItemState.read(.requiresApproval, requested: false).isRegistered)
    }

    @Test func unsuccessfulChangesExplainWhatHappened() {
        #expect(LoginItemState.read(.notRegistered, requested: true) == .addFailed)
        #expect(LoginItemState.read(.notFound, requested: true) == .notInApplications)
        let failure = LoginItemState.read(.enabled, requested: false, removing: true)
        #expect(failure == .removeFailed)
        #expect(failure.isRegistered)
        #expect(LoginItemState.read(.notRegistered, requested: false, removing: true) == .off)
    }

    @MainActor
    @Test func permissionAndFailureHintsFitThePanel() {
        let model = AppModel(isDemo: true)
        func size(_ state: LoginItemState) -> NSSize {
            model.show(.init(recent: [], thumbnails: [:], copied: nil, todayCount: 0, now: Date(), loginItem: state))
            return NSHostingView(rootView: PanelView(model: model, close: {})).fittingSize
        }
        let normal = size(.on)
        #expect(size(.off) == normal)
        for state in [LoginItemState.needsApproval, .notInApplications, .addFailed, .removeFailed] {
            let measured = size(state)
            #expect(measured.width == normal.width)
            #expect(measured.height > normal.height)
        }
        model.setOpensAtLogin(false)
        #expect(model.loginItem == .off)
        model.setOpensAtLogin(true)
        #expect(model.loginItem == .on)
    }
}
