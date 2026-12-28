import UIKit

/// Active interface orientation label for camera preview/capture alignment.
enum BoothInterfaceOrientation {
    static func currentLabel() -> String {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive })
        else { return "unknown" }
        switch scene.interfaceOrientation {
        case .portrait: return "portrait"
        case .portraitUpsideDown: return "portraitUpsideDown"
        case .landscapeLeft: return "landscapeLeft"
        case .landscapeRight: return "landscapeRight"
        case .unknown: return "unknown"
        @unknown default: return "other"
        }
    }

    static var isLandscape: Bool {
        currentLabel().hasPrefix("landscape")
    }

    /// Fallback `AVCaptureConnection` rotation when `RotationCoordinator` is unavailable.
    static func fallbackCaptureAngle() -> CGFloat {
        switch currentLabel() {
        case "landscapeRight": return 0
        case "landscapeLeft": return 180
        case "portraitUpsideDown": return 270
        default: return 90
        }
    }
}