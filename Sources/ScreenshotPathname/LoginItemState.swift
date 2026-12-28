import ServiceManagement

/// The switch shows registration. A registered item can still need the user's approval.
enum LoginItemState: Equatable {
    case off, on, needsApproval, notInApplications, addFailed, removeFailed

    var isRegistered: Bool {
        self == .on || self == .needsApproval || self == .removeFailed
    }

    var message: String? {
        switch self {
        case .off, .on: nil
        case .needsApproval: "Needs your approval."
        case .notInApplications: "Move Screenshot Pathname to Applications first."
        case .addFailed: "Couldn’t add it to Login Items."
        case .removeFailed: "Couldn’t remove it from Login Items."
        }
    }

    static func read(_ status: SMAppService.Status, requested: Bool, removing: Bool = false) -> Self {
        switch status {
        case .enabled: removing ? .removeFailed : .on
        case .requiresApproval: removing ? .removeFailed : .needsApproval
        case .notFound: requested ? .notInApplications : .off
        default: requested ? .addFailed : .off
        }
    }

    /// A removal in System Settings while the app is running takes precedence
    /// over the stored choice. Waiting for approval isn't a removal.
    func wasRemoved(_ status: SMAppService.Status) -> Bool {
        isRegistered && status == .notRegistered
    }
}
