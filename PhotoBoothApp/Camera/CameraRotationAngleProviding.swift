import CoreGraphics
import Foundation

/// Supplies horizon-level still capture rotation from the live preview coordinator.
protocol CameraRotationAngleProviding: AnyObject {
    func horizonLevelCaptureRotationAngle() -> CGFloat
}