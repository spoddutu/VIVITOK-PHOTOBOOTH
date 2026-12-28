import Foundation

extension Notification.Name {
    /// Posted when the guest rotates the iPad; preview should rebuild rotation coordinator.
    static let boothInterfaceOrientationDidChange = Notification.Name("boothInterfaceOrientationDidChange")
}