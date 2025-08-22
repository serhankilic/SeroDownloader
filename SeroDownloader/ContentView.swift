import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = DownloadViewModel()
    @State private var isHovering = false
    @State private var isButtonHovering = false
    
    var body: some View {
        ZStack {
            // Modern Gradient Background
            LinearGradient(
                colors: [
                    Color(NSColor.windowBackgroundColor).opacity(0.95),
                    Color.blue.opacity(0.1),
                    Color.purple.opacity(0.05)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // Subtle Pattern Overlay
            Rectangle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.1),
                            Color.clear,
                            Color.black.opacity(0.02)
                        ],
                        center: .topTrailing,
                        startRadius: 0,
                        endRadius: 600
                    )
                )
                .ignoresSafeArea()
            
            VStack(spacing: 32) {
                // Modern Header Section
                VStack(spacing: 8) {
                    HStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [.blue, .purple],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 12, height: 12)
                            .shadow(color: .blue.opacity(0.3), radius: 4)
                        
                        Text("Sero")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.primary, .blue],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        
                        Text("Downloader")
                            .font(.system(size: 32, weight: .light, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    
                    Text("Fast YouTube downloads with style")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary.opacity(0.8))
                        .tracking(0.5)
                }
                .padding(.top, 20)
                
                // Main Content Card
                VStack(spacing: 24) {
                    // URL Input Section
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "link")
                                .foregroundColor(.blue)
                                .font(.system(size: 14, weight: .semibold))
                            
                            Text("YouTube URL")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(.primary)
                        }
                        
                        ZStack {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(
                                            isHovering || !viewModel.youtubeURL.isEmpty
                                            ? Color.blue.opacity(0.4)
                                            : Color.gray.opacity(0.2),
                                            lineWidth: 1
                                        )
                                )
                                .shadow(color: .black.opacity(0.02), radius: 1, y: 1)
                            
                            TextField("Paste your YouTube link here...", text: $viewModel.youtubeURL)
                                .textFieldStyle(.plain)
                                .font(.system(size: 14, design: .rounded))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .onHover { hovering in
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        isHovering = hovering
                                    }
                                }
                                .onSubmit {
                                    viewModel.validateURL()
                                }
                        }
                        
                        if !viewModel.urlError.isEmpty {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.red)
                                    .font(.system(size: 12))
                                
                                Text(viewModel.urlError)
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundColor(.red)
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                        }
                    }
                    
                    // Quality Selection
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "video")
                                .foregroundColor(.purple)
                                .font(.system(size: 14, weight: .semibold))
                            
                            Text("Quality")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(.primary)
                        }
                        
                        Picker("Quality", selection: $viewModel.selectedQuality) {
                            ForEach(DownloadQuality.allCases, id: \.self) { quality in
                                Text(quality.displayName)
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .tag(quality)
                            }
                        }
                        .pickerStyle(.segmented)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.3))
                        .cornerRadius(10)
                    }
                    
                    // Download Button
                    Button(action: {
                        Task {
                            await viewModel.startDownload()
                        }
                    }) {
                        HStack(spacing: 12) {
                            if viewModel.isDownloading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "arrow.down.to.line")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            
                            Text(viewModel.isDownloading ? "Downloading..." : "Start Download")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            ZStack {
                                if viewModel.youtubeURL.isEmpty || viewModel.isDownloading {
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color.gray.opacity(0.3))
                                } else {
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(
                                            LinearGradient(
                                                colors: isButtonHovering
                                                ? [.blue.opacity(0.9), .purple.opacity(0.9)]
                                                : [.blue, .purple],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .shadow(
                                            color: .blue.opacity(0.3),
                                            radius: isButtonHovering ? 12 : 6,
                                            y: isButtonHovering ? 6 : 3
                                        )
                                }
                            }
                        )
                        .scaleEffect(isButtonHovering && !viewModel.isDownloading ? 1.02 : 1.0)
                        .animation(.easeInOut(duration: 0.2), value: isButtonHovering)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.youtubeURL.isEmpty || viewModel.isDownloading)
                    .onHover { hovering in
                        isButtonHovering = hovering
                    }
                }
                .padding(32)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 20)
                            .fill(.ultraThinMaterial)
                        
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.2),
                                        Color.clear,
                                        Color.black.opacity(0.05)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    }
                )
                .shadow(color: .black.opacity(0.04), radius: 20, y: 10)
                .shadow(color: .black.opacity(0.02), radius: 1, y: 1)
                
                // Progress Section
                if viewModel.isDownloading || viewModel.downloadProgress > 0 {
                    VStack(spacing: 16) {
                        HStack {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 8, height: 8)
                                .opacity(viewModel.isDownloading ? 1 : 0.5)
                                .scaleEffect(viewModel.isDownloading ? 1.2 : 1.0)
                                .animation(
                                    viewModel.isDownloading
                                    ? .easeInOut(duration: 1).repeatForever(autoreverses: true)
                                    : .none,
                                    value: viewModel.isDownloading
                                )
                            
                            Text("Progress")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundColor(.secondary)
                            
                            Spacer()
                            
                            Text("\(Int(viewModel.downloadProgress))%")
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundColor(.blue)
                        }
                        
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.3))
                                .frame(height: 8)
                            
                            RoundedRectangle(cornerRadius: 6)
                                .fill(
                                    LinearGradient(
                                        colors: [.blue, .purple],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(8, CGFloat(viewModel.downloadProgress) / 100 * 280), height: 8)
                                .animation(.easeInOut(duration: 0.3), value: viewModel.downloadProgress)
                        }
                        .frame(maxWidth: 280)
                        
                        Text(viewModel.currentStatus)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    .padding(20)
                    .background(.ultraThinMaterial)
                    .cornerRadius(16)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)).combined(with: .offset(y: 10)))
                }
                
                // Status Messages
                if !viewModel.statusMessage.isEmpty {
                    HStack {
                        Image(systemName: viewModel.hasError ? "xmark.circle.fill" : "checkmark.circle.fill")
                            .foregroundColor(viewModel.hasError ? .red : .green)
                            .font(.system(size: 14))
                        
                        Text(viewModel.statusMessage)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundColor(viewModel.hasError ? .red : .green)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(viewModel.hasError ? Color.red.opacity(0.1) : Color.green.opacity(0.1))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(viewModel.hasError ? Color.red.opacity(0.2) : Color.green.opacity(0.2))
                            )
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
                
                Spacer()
                
                // Footer
                Text("Downloads saved to ~/Downloads/YTDownloader")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary.opacity(0.7))
                    .tracking(0.3)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert("Missing Dependencies", isPresented: $viewModel.showingDependencyAlert) {
            Button("Install with Homebrew") {
                viewModel.openHomebrewInstructions()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(viewModel.dependencyAlertMessage)
        }
        .alert("Error", isPresented: $viewModel.showingErrorAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.errorMessage)
        }
    }
}
