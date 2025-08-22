import Foundation
import SwiftUI

// DownloadQuality enum'unuz zaten var - bu satırları silin

// Video format bilgisi için struct
struct VideoFormat: Identifiable {
    let id: String
    let ext: String
    let resolution: String
    let note: String
    let fullDescription: String
    
    var displayName: String {
        if resolution.isEmpty {
            return "\(ext.uppercased()) - \(note)"
        } else {
            return "\(ext.uppercased()) - \(resolution) - \(note)"
        }
    }
    
    var isAudioOnly: Bool {
        return note.lowercased().contains("audio only") ||
               ext.lowercased() == "m4a" ||
               ext.lowercased() == "mp3"
    }
    
    var isVideoOnly: Bool {
        return note.lowercased().contains("video only")
    }
}

// Video bilgilerini tutmak için struct
struct VideoInfo: Codable {
    let title: String?
    let duration: Double?
    let uploader: String?
    let view_count: Int?
    let like_count: Int?
    let thumbnail: String?
    
    var durationFormatted: String {
        guard let duration = duration else { return "Bilinmiyor" }
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

@MainActor
class DownloadManager: ObservableObject {
    
    func checkDependencies() async -> (isValid: Bool, message: String) {
        return await withCheckedContinuation { continuation in
            let possiblePaths = [
                "/opt/homebrew/bin/yt-dlp", // Apple Silicon Mac'ler için
                "/usr/local/bin/yt-dlp",
                "/usr/bin/yt-dlp"
            ]
            
            var found = false
            
            // Sıralı olarak kontrol et
            for path in possiblePaths {
                if FileManager.default.fileExists(atPath: path) {
                    found = true
                    print("yt-dlp found at: \(path)")
                    break
                }
            }
            
            if !found {
                // PATH'den son deneme
                let process = Process()
                process.executableURL = URL(filePath: "/bin/bash")
                process.arguments = ["-c", "which yt-dlp 2>/dev/null"]
                
                let pipe = Foundation.Pipe()
                process.standardOutput = pipe
                
                do {
                    try process.run()
                    process.waitUntilExit()
                    
                    if process.terminationStatus == 0 {
                        let data = pipe.fileHandleForReading.readDataToEndOfFile()
                        if let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !path.isEmpty {
                            found = true
                            print("yt-dlp found in PATH: \(path)")
                        }
                    }
                } catch {
                    print("PATH check failed: \(error)")
                }
            }
            
            if found {
                continuation.resume(returning: (true, ""))
            } else {
                continuation.resume(returning: (false, "yt-dlp yüklü değil. Lütfen şu komutla yükleyin:\nbrew install yt-dlp"))
            }
        }
    }
    
    // YENİ FONKSİYON: Mevcut formatları listele
    func getAvailableFormats(url: String) async -> (formats: [VideoFormat], error: String?) {
        guard let ytDlpPath = await findYtDlpPath() else {
            return ([], "yt-dlp bulunamadı")
        }
        
        let cleanURL = normalizeYouTubeURL(url)
        
        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(filePath: ytDlpPath)
            process.arguments = [
                "--list-formats",
                "--no-playlist",
                "--no-warnings",
                cleanURL
            ]
            
            let outputPipe = Foundation.Pipe()
            let errorPipe = Foundation.Pipe()
            process.standardOutput = outputPipe
            process.standardError = errorPipe
            
            do {
                try process.run()
                
                process.terminationHandler = { _ in
                    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                    let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                    
                    let outputString = String(data: outputData, encoding: .utf8) ?? ""
                    let errorString = String(data: errorData, encoding: .utf8) ?? ""
                    
                    if process.terminationStatus != 0 {
                        continuation.resume(returning: ([], "Format listesi alınamadı: \(errorString)"))
                        return
                    }
                    
                    // parseFormats'ı Task içinde çağır
                    Task {
                        let formats = await self.parseFormats(from: outputString)
                        continuation.resume(returning: (formats, nil))
                    }
                }
            } catch {
                continuation.resume(returning: ([], "Process başlatılamadı: \(error.localizedDescription)"))
            }
        }
    }
    
    private func parseFormats(from output: String) async -> [VideoFormat] {
        var formats: [VideoFormat] = []
        let lines = output.components(separatedBy: .newlines)
        
        for line in lines {
            // Format satırlarını parse et
            // Örnek: "22          mp4   1280x720    720p  179k , avc1.64001F, 30fps, mp4a.40.2 (44100Hz)"
            let components = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            
            if components.count >= 4 &&
               components[0].allSatisfy({ $0.isNumber || $0 == "-" }) && // Format ID
               !line.contains("format code") && // Header satırını atla
               !line.contains("---") { // Ayraç satırını atla
                
                let formatID = components[0]
                let ext = components.count > 1 ? components[1] : ""
                let resolution = components.count > 2 ? components[2] : ""
                let note = components.count > 3 ? components[3] : ""
                
                let format = VideoFormat(
                    id: formatID,
                    ext: ext,
                    resolution: resolution,
                    note: note,
                    fullDescription: line.trimmingCharacters(in: .whitespaces)
                )
                
                formats.append(format)
            }
        }
        
        return formats
    }
    
    func downloadVideo(url: String, quality: DownloadQuality, formatID: String? = nil, progressCallback: @escaping (Double, String) -> Void) async throws {
        let cleanURL = normalizeYouTubeURL(url)
        
        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        let downloadPath = homeURL.appendingPathComponent("Downloads/YTDownloader").path
        
        // Downloads klasörünü oluştur
        try FileManager.default.createDirectory(atPath: downloadPath, withIntermediateDirectories: true, attributes: nil)
        
        await MainActor.run {
            progressCallback(5, "İndirme hazırlanıyor...")
        }
        
        guard let ytDlpPath = await findYtDlpPath() else {
            throw NSError(domain: "DownloadManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "yt-dlp executable bulunamadı"])
        }
        
        print("🚀 Using yt-dlp at: \(ytDlpPath)")
        
        let process = Process()
        process.executableURL = URL(filePath: ytDlpPath)
        
        // Temel arguments - Daha basit yaklaşım
        var arguments = [
            "--no-playlist",
            "--output", "\(downloadPath)/%(title).200s.%(ext)s",
            "--restrict-filenames",
            "--newline",
            "--progress"
        ]
        
        // FFmpeg location ekle (varsa)
        if let ffmpegPath = await findFFmpegPath() {
            arguments.append(contentsOf: ["--ffmpeg-location", ffmpegPath])
            print("🎬 FFmpeg found at: \(ffmpegPath)")
        }
        
        // Format seçimi - Sadece ses için özel, video için varsayılan
        if let formatID = formatID {
            // Kullanıcı belirli bir format seçtiyse
            arguments.append(contentsOf: ["--format", formatID])
        } else {
            // Sadece ses indirmesi için özel ayar
            switch quality {
            case .audioOnly:
                arguments.append(contentsOf: ["--extract-audio", "--audio-format", "mp3"])
            default:
                // Video için hiçbir format belirtme - yt-dlp'nin varsayılanını kullan
                break
            }
        }
        
        // URL'yi en sona ekle
        arguments.append(cleanURL)
        process.arguments = arguments
        
        print("📋 Full command: \(ytDlpPath) \(arguments.joined(separator: " "))")
        
        // Output pipe'ları ayarla
        let outputPipe = Foundation.Pipe()
        let errorPipe = Foundation.Pipe()
        
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        
        // Real-time output okuma
        var allOutput = ""
        var allErrors = ""
        
        let outputHandle = outputPipe.fileHandleForReading
        let errorHandle = errorPipe.fileHandleForReading
        
        // Output monitoring
        outputHandle.readabilityHandler = { handle in
            let data = handle.availableData
            if let output = String(data: data, encoding: .utf8), !output.isEmpty {
                allOutput += output
                Task { @MainActor in
                    self.parseProgress(output: output, callback: progressCallback)
                }
            }
        }
        
        // Error monitoring
        errorHandle.readabilityHandler = { handle in
            let data = handle.availableData
            if let error = String(data: data, encoding: .utf8), !error.isEmpty {
                allErrors += error
                print("⚠️ yt-dlp stderr: \(error)")
            }
        }
        
        do {
            await MainActor.run {
                progressCallback(10, "yt-dlp başlatılıyor...")
            }
            
            try process.run()
            
            // Process'in bitmesini bekle
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                process.terminationHandler = { _ in
                    continuation.resume()
                }
            }
            
            // Cleanup
            outputHandle.readabilityHandler = nil
            errorHandle.readabilityHandler = nil
            
            // Son çıktıları oku
            let remainingOutput = outputPipe.fileHandleForReading.readDataToEndOfFile()
            let remainingErrors = errorPipe.fileHandleForReading.readDataToEndOfFile()
            
            if let finalOutput = String(data: remainingOutput, encoding: .utf8), !finalOutput.isEmpty {
                allOutput += finalOutput
            }
            if let finalErrors = String(data: remainingErrors, encoding: .utf8), !finalErrors.isEmpty {
                allErrors += finalErrors
            }
            
            print("✅ yt-dlp finished with status: \(process.terminationStatus)")
            print("📄 Full output: \(allOutput)")
            print("📄 Full errors: \(allErrors)")
            
            // Hata kontrolü
            if process.terminationStatus != 0 {
                print("❌ yt-dlp failed with status: \(process.terminationStatus)")
                print("❌ Error output: \(allErrors)")
                
                // Specific error messages
                var userMessage = "İndirme sırasında hata oluştu"
                if allErrors.contains("Requested format is not available") {
                    userMessage = "İstenen kalite mevcut değil. Farklı bir kalite deneyin."
                } else if allErrors.contains("Video unavailable") {
                    userMessage = "Video mevcut değil veya gizli."
                } else if allErrors.contains("Private video") {
                    userMessage = "Video özel, erişim yok."
                } else if allErrors.contains("Sign in to confirm your age") {
                    userMessage = "Video yaş sınırı nedeniyle indirilemedi."
                } else if !allErrors.isEmpty {
                    userMessage = "Hata: \(allErrors.prefix(200))..." // İlk 200 karakter
                }
                
                throw NSError(domain: "DownloadManager",
                             code: Int(process.terminationStatus),
                             userInfo: [NSLocalizedDescriptionKey: userMessage])
            }
            
            // İndirilen dosyaları kontrol et
            await checkDownloadedFiles(at: downloadPath, callback: progressCallback)
            
        } catch {
            print("💥 Process execution error: \(error)")
            throw error
        }
    }
    
    private func checkDownloadedFiles(at path: String, callback: @escaping (Double, String) -> Void) async {
        do {
            print("🔍 Checking download path: \(path)")
            
            // Önce klasörün var olup olmadığını kontrol et
            var isDirectory: ObjCBool = false
            let pathExists = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            
            print("📁 Path exists: \(pathExists), is directory: \(isDirectory.boolValue)")
            
            if !pathExists {
                print("❌ Download directory doesn't exist!")
                await MainActor.run {
                    callback(100, "İndirme klasörü bulunamadı")
                }
                return
            }
            
            let allFiles = try FileManager.default.contentsOfDirectory(atPath: path)
            print("📂 All files in directory: \(allFiles)")
            
            // Tüm dosyaları detaylı listele
            for file in allFiles {
                let fullPath = "\(path)/\(file)"
                let attributes = try? FileManager.default.attributesOfItem(atPath: fullPath)
                let size = attributes?[.size] as? Int64 ?? 0
                print("📄 File: \(file) - Size: \(size) bytes")
            }
            
            // Medya dosyalarını daha geniş filtrele
            let mediaFiles = allFiles.filter { file in
                let lowercased = file.lowercased()
                return lowercased.hasSuffix(".mp4") ||
                       lowercased.hasSuffix(".webm") ||
                       lowercased.hasSuffix(".mkv") ||
                       lowercased.hasSuffix(".avi") ||
                       lowercased.hasSuffix(".mov") ||
                       lowercased.hasSuffix(".m4v") ||
                       lowercased.hasSuffix(".mp3") ||
                       lowercased.hasSuffix(".m4a") ||
                       lowercased.hasSuffix(".aac") ||
                       lowercased.hasSuffix(".ogg") ||
                       lowercased.hasSuffix(".wav") ||
                       lowercased.hasSuffix(".flac") ||
                       // Geçici dosyalar da olabilir
                       lowercased.hasSuffix(".part") ||
                       lowercased.hasSuffix(".tmp") ||
                       // YouTube'dan gelen garip uzantılar
                       lowercased.contains("f140") ||
                       lowercased.contains("f18") ||
                       lowercased.contains("f22")
            }
            
            print("🎵 Media files found: \(mediaFiles)")
            
            // Eğer medya dosyası yoksa tüm dosyaları kontrol et
            if mediaFiles.isEmpty {
                print("⚠️ No media files found, checking all files...")
                let nonHiddenFiles = allFiles.filter { !$0.hasPrefix(".") && !$0.hasPrefix("Icon") }
                print("👁️ Non-hidden files: \(nonHiddenFiles)")
                
                await MainActor.run {
                    if nonHiddenFiles.isEmpty {
                        callback(100, "İndirme tamamlandı ama dosya bulunamadı. Klasör boş.")
                    } else {
                        callback(100, "İndirme tamamlandı! \(nonHiddenFiles.count) dosya var (medya dosyası bulunamadı)")
                    }
                }
            } else {
                await MainActor.run {
                    callback(100, "İndirme tamamlandı! \(mediaFiles.count) medya dosyası indirildi")
                }
            }
            
        } catch {
            print("❌ Error checking files: \(error)")
            await MainActor.run {
                callback(100, "İndirme tamamlandı, dosya kontrolünde hata: \(error.localizedDescription)")
            }
        }
    }
    
    private func findYtDlpPath() async -> String? {
        // Apple Silicon önceliği
        let appleM2Path = "/opt/homebrew/bin/yt-dlp"
        if FileManager.default.fileExists(atPath: appleM2Path) {
            return appleM2Path
        }
        
        let possiblePaths = [
            "/usr/local/bin/yt-dlp",    // Intel Mac
            "/usr/bin/yt-dlp"
        ]
        
        for path in possiblePaths {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        
        // PATH'den kontrol et
        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(filePath: "/bin/bash")
            process.arguments = ["-c", "which yt-dlp 2>/dev/null"]
            
            let pipe = Foundation.Pipe()
            process.standardOutput = pipe
            
            do {
                try process.run()
                process.waitUntilExit()
                
                if process.terminationStatus == 0 {
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    if let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !path.isEmpty {
                        continuation.resume(returning: path)
                        return
                    }
                }
            } catch {
                print("which yt-dlp failed: \(error)")
            }
            
            continuation.resume(returning: nil)
        }
    }
    
    private func findFFmpegPath() async -> String? {
        let possiblePaths = [
            "/opt/homebrew/bin/ffmpeg",  // Apple Silicon
            "/usr/local/bin/ffmpeg",     // Intel Mac
            "/usr/bin/ffmpeg"
        ]
        
        for path in possiblePaths {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        
        // PATH'den kontrol
        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(filePath: "/bin/bash")
            process.arguments = ["-c", "which ffmpeg 2>/dev/null"]
            
            let pipe = Foundation.Pipe()
            process.standardOutput = pipe
            
            do {
                try process.run()
                process.waitUntilExit()
                
                if process.terminationStatus == 0 {
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    if let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !path.isEmpty {
                        continuation.resume(returning: path)
                        return
                    }
                }
            } catch {
                print("which ffmpeg failed: \(error)")
            }
            
            continuation.resume(returning: nil)
        }
    }
    
    private func normalizeYouTubeURL(_ url: String) -> String {
        if url.contains("youtube.com/shorts/") || url.contains("youtu.be/") {
            if let videoID = extractVideoID(from: url) {
                return "https://www.youtube.com/watch?v=\(videoID)"
            }
        }
        return url
    }
    
    private func extractVideoID(from url: String) -> String? {
        let patterns = [
            #"(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/shorts/)([a-zA-Z0-9_-]{11})"#,
            #"youtube\.com/embed/([a-zA-Z0-9_-]{11})"#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
               let match = regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)),
               let range = Range(match.range(at: 1), in: url) {
                return String(url[range])
            }
        }
        return nil
    }
    
    @MainActor
    private func parseProgress(output: String, callback: @escaping (Double, String) -> Void) {
        let lines = output.components(separatedBy: .newlines)
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            
            if !trimmedLine.isEmpty {
                print("📺 yt-dlp: \(trimmedLine)")
            }
            
            // Progress parsing - daha güvenilir
            if trimmedLine.contains("%") {
                // [download]  45.2% of 12.34MiB at 1.23MiB/s ETA 00:05 gibi formatlar
                if let percentMatch = trimmedLine.range(of: #"\d+\.?\d*%"#, options: .regularExpression) {
                    let percentStr = String(trimmedLine[percentMatch]).dropLast() // % işaretini çıkar
                    if let percent = Double(percentStr) {
                        let message = "İndiriliyor... \(Int(percent))%"
                        callback(percent, message)
                        continue
                    }
                }
            }
            
            // Status mesajları
            if trimmedLine.contains("[download]") {
                if trimmedLine.contains("Downloading webpage") || trimmedLine.contains("Extracting") {
                    callback(5, "Video bilgileri alınıyor...")
                } else if trimmedLine.contains("Downloading JSON") || trimmedLine.contains("formats") {
                    callback(8, "Format bilgileri alınıyor...")
                } else if trimmedLine.contains("Destination:") {
                    callback(15, "İndirme başlıyor...")
                } else if trimmedLine.contains("100%") || trimmedLine.contains("downloaded") {
                    callback(90, "İndirme tamamlandı...")
                }
            } else if trimmedLine.contains("[ffmpeg]") {
                callback(95, "Video işleniyor...")
            } else if trimmedLine.contains("Deleting original file") {
                callback(98, "Son işlemler...")
            }
            
            // Hata mesajları
            if trimmedLine.lowercased().contains("error") && !trimmedLine.contains("WARNING") {
                print("❌ yt-dlp ERROR: \(trimmedLine)")
            }
        }
    }
    
    func getVideoInfo(url: String) async throws -> VideoInfo? {
        guard let ytDlpPath = await findYtDlpPath() else {
            throw NSError(domain: "DownloadManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "yt-dlp bulunamadı"])
        }
        
        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(filePath: ytDlpPath)
            process.arguments = [
                "--dump-json",
                "--no-playlist",
                "--no-warnings",
                normalizeYouTubeURL(url)
            ]
            
            let pipe = Foundation.Pipe()
            process.standardOutput = pipe
            process.standardError = Foundation.Pipe() // Error'ları görmezden gel
            
            do {
                try process.run()
                
                process.terminationHandler = { _ in
                    if process.terminationStatus == 0 {
                        let data = pipe.fileHandleForReading.readDataToEndOfFile()
                        if let jsonString = String(data: data, encoding: .utf8),
                           let jsonData = jsonString.data(using: .utf8),
                           let videoInfo = try? JSONDecoder().decode(VideoInfo.self, from: jsonData) {
                            continuation.resume(returning: videoInfo)
                        } else {
                            continuation.resume(returning: nil)
                        }
                    } else {
                        continuation.resume(returning: nil)
                    }
                }
            } catch {
                print("Video info error: \(error)")
                continuation.resume(returning: nil)
            }
        }
    }
}
