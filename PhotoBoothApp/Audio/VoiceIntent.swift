import Foundation

/// Parsed guest voice command mapped to booth actions.
enum VoiceIntent: Equatable, Sendable {
    case selectSetupChoice(choiceId: String)
    case setupBack
    case snap
    case cancel
    case retake(slotNumber: Int)
    case looksGood
    case beginEdit
    case commitSlotEdit
    case cancelSlotEdit
    case selectStyle(id: String)
    case autoEnhance
    case undo
    case printCopies(Int)
    case continuePoseGallery
    case poseGalleryNext
    case poseGalleryPrevious
    case takeMorePhotos
    case finishSharing
    case finishSession
    case setRating(Int)
    case addTag(String)
    case none
}