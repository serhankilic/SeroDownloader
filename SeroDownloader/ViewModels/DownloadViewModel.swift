import SwiftUI
import Foundation

@MainActor
class DownloadViewModel: ObservableObject {
    @Published var youtubeURL: String = ""
    @Published var selectedQuality: DownloadQuality = .best
    @Published var isDownloading: Bool = false
    @Published var downloadProgress: Double = 0.0
    @Published var currentStatus: String = ""
    @Published var statusMessage: String = ""
    @Published var hasError: Bool = false
    @Published var urlError: String = ""
    
    // Alert states
    @Published var showingDependencyAlert: Bool = false
    @Published var showingErrorAlert: Bool = false
    @Published var dependencyAlertMessage: String = ""
    @Published var errorMessage: String = ""
    
    private let downloadManager = DownloadManager()
    
    func validateURL() {
        urlError = ""
        
        guard !youtubeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            urlError = "Please enter a YouTube URL"
            return
        }
        
        let url = youtubeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Geliştirilmiş YouTube URL validation (Shorts dahil)
        let youtubePatterns = [
            // Normal YouTube videoları
            "youtube.com/watch",
            "youtu.be/",
            "youtube.com/embed/",
            "youtube.com/v/",
            "m.youtube.com/watch",
            
            // YouTube Shorts
            "youtube.com/shorts/",
            "m.youtube.com/shorts/",
            "www.youtube.com/shorts/",
            
            // YouTube Music
            "music.youtube.com/watch",
            
            // YouTube Live
            "youtube.com/live/",
            
            // Diğer formatlar
            "youtube.com/playlist",
            "youtube.com/channel/",
            "youtube.com/user/",
            "youtube.com/c/"
        ]
        
        let isValidYouTube = youtubePatterns.contains { pattern in
            url.lowercased().contains(pattern)
        }
        
        // Regex ile daha detaylı kontrol
        if !isValidYouTube {
            // YouTube URL regex pattern'i
            let regexPatterns = [
                // youtube.com/watch?v=VIDEO_ID
                #"(?:https?://)?(?:www\.)?youtube\.com/watch\?v=([a-zA-Z0-9_-]{11})"#,
                
                // youtu.be/VIDEO_ID
                #"(?:https?://)?youtu\.be/([a-zA-Z0-9_-]{11})"#,
                
                // youtube.com/shorts/VIDEO_ID
                #"(?:https?://)?(?:www\.)?youtube\.com/shorts/([a-zA-Z0-9_-]{11})"#,
                
                // youtube.com/embed/VIDEO_ID
                #"(?:https?://)?(?:www\.)?youtube\.com/embed/([a-zA-Z0-9_-]{11})"#,
                
                // youtube.com/v/VIDEO_ID
                #"(?:https?://)?(?:www\.)?youtube\.com/v/([a-zA-Z0-9_-]{11})"#
            ]
            
            var isValid = false
            for pattern in regexPatterns {
                do {
                    let regex = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
                    let matches = regex.matches(in: url, options: [], range: NSRange(location: 0, length: url.utf16.count))
                    if !matches.isEmpty {
                        isValid = true
                        break
                    }
                } catch {
                    continue
                }
            }
            
            if !isValid {
                urlError = "Please enter a valid YouTube URL (including Shorts)"
            }
        }
    }

    // Ayrıca URL'yi normalize etmek için helper function
    func normalizeYouTubeURL(_ url: String) -> String {
        var normalizedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // https:// yoksa ekle
        if !normalizedURL.hasPrefix("http://") && !normalizedURL.hasPrefix("https://") {
            normalizedURL = "https://" + normalizedURL
        }
        
        // m.youtube.com'u www.youtube.com'a çevir
        normalizedURL = normalizedURL.replacingOccurrences(of: "m.youtube.com", with: "www.youtube.com")
        
        return normalizedURL
    }
    
    func startDownload() async {
        validateURL()
        guard urlError.isEmpty else { return }
        
        // Reset state
        isDownloading = true
        downloadProgress = 0.0
        currentStatus = "Preparing download..."
        statusMessage = ""
        hasError = false
        
        do {
            // Check dependencies
            let dependencyCheck = await downloadManager.checkDependencies()
            if !dependencyCheck.isValid {
                dependencyAlertMessage = dependencyCheck.message
                showingDependencyAlert = true
                isDownloading = false
                return
            }
            
            // URL'yi normalize et
            let normalizedURL = normalizeYouTubeURL(youtubeURL)
            
            // Start download
            try await downloadManager.downloadVideo(
                url: normalizedURL,
                quality: selectedQuality,
                progressCallback: { [weak self] progress, status in
                    Task { @MainActor in
                        self?.downloadProgress = progress
                        self?.currentStatus = status
                    }
                }
            )
            
            // Success
            statusMessage = "Download completed successfully!"
            hasError = false
            currentStatus = "Completed"
            
            // URL'yi temizle
            youtubeURL = ""
            
        } catch {
            // Handle error
            hasError = true
            statusMessage = "Download failed"
            
            let errorString = error.localizedDescription
            
            // Hata mesajlarını daha user-friendly yap
            if errorString.contains("not installed") {
                errorMessage = "yt-dlp is not properly installed. Please install it using Homebrew:\n\nbrew install yt-dlp"
            } else if errorString.contains("Unsupported URL") {
                errorMessage = "This YouTube URL is not supported. Please try a different video."
            } else if errorString.contains("Private video") {
                errorMessage = "This video is private and cannot be downloaded."
            } else if errorString.contains("Video unavailable") {
                errorMessage = "This video is not available in your region or has been deleted."
            } else {
                errorMessage = "Download failed: \(errorString)"
            }
            
            showingErrorAlert = true
        }
        
        isDownloading = false
    }
    
    func openHomebrewInstructions() {
        if let url = URL(string: "https://brew.sh") {
            NSWorkspace.shared.open(url)
        }
    }
}
