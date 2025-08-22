import Foundation

enum DownloadQuality: String, CaseIterable, Identifiable {
    case best = "best"
    case video1080p = "best[height<=1080]"
    case video720p = "best[height<=720]"
    case audioOnly = "bestaudio"
    
    var id: String { rawValue }  // Bu satırı ekleyin
    
    var displayName: String {
        switch self {
        case .best:
            return "Best Quality"
        case .video1080p:
            return "1080p"
        case .video720p:
            return "720p"
        case .audioOnly:
            return "Audio Only"
        }
    }
    
    var formatDescription: String {
        switch self {
        case .best:
            return "best"
        case .video1080p:
            return "best[height<=1080]"
        case .video720p:
            return "best[height<=720]"
        case .audioOnly:
            return "bestaudio/best"
        }
    }
}
