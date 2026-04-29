import SwiftUI
import UIKit
import AVKit

struct ExportView: View {
    let session: CalibrationSession
    let onReset: () -> Void

    @State private var showingShare = false
    @State private var shareItems: [Any] = []
    @State private var previewURL: URL? = nil        // video to preview
    @State private var showingFilePicker = false     // save-to-Files picker

    private var sessionFiles: [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: session.directory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: .skipsHiddenFiles
        )) ?? []
        return urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.green)
                    Text("Session Complete")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    Text(session.directory.lastPathComponent)
                        .font(.caption.monospaced())
                        .foregroundColor(.white.opacity(0.4))
                }
                .padding(.top, 60)
                .padding(.bottom, 32)

                // File list — tap .mp4 to preview
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(sessionFiles, id: \.lastPathComponent) { file in
                        FileRow(url: file) {
                            if file.pathExtension.lowercased() == "mp4" {
                                previewURL = file
                            }
                        }
                        if file != sessionFiles.last {
                            Divider().background(Color.white.opacity(0.08))
                        }
                    }
                }
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 24)

                Spacer()

                // Actions
                VStack(spacing: 12) {
                    // Save all files to Files app directly
                    Button {
                        showingFilePicker = true
                    } label: {
                        Label("Save to Files", systemImage: "folder.badge.plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.green)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    // Share / AirDrop
                    Button {
                        shareItems = sessionFiles
                        showingShare = true
                    } label: {
                        Label("Share / AirDrop", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button("New Session", action: onReset)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.55))
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 48)
            }
        }
        // Video preview sheet
        .fullScreenCover(item: $previewURL) { url in
            VideoPreviewSheet(url: url) { previewURL = nil }
        }
        // Save to Files picker
        .sheet(isPresented: $showingFilePicker) {
            DocumentExportPicker(urls: sessionFiles)
        }
        // Share sheet
        .sheet(isPresented: $showingShare) {
            ShareSheet(items: shareItems)
        }
    }
}

// MARK: - File row

private struct FileRow: View {
    let url: URL
    let onTap: () -> Void

    private var sizeString: String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    private var isVideo: Bool { url.pathExtension.lowercased() == "mp4" }

    private var icon: String {
        switch url.pathExtension.lowercased() {
        case "mp4":  return "play.circle.fill"
        case "csv":  return "tablecells"
        case "json": return "doc.text"
        default:     return "doc"
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(isVideo ? .cyan : .white.opacity(0.5))
                    .frame(width: 20)
                Text(url.lastPathComponent)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(isVideo ? .cyan : .white.opacity(0.85))
                Spacer()
                Text(sizeString)
                    .font(.caption.monospaced())
                    .foregroundColor(.white.opacity(0.4))
                if isVideo {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.25))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .disabled(!isVideo)
    }
}

// MARK: - Video preview (full-screen)

private struct VideoPreviewSheet: View {
    let url: URL
    let onDismiss: () -> Void

    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            }
            VStack {
                HStack {
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(20)
                    }
                }
                Spacer()
            }
        }
        .onAppear {
            player = AVPlayer(url: url)
            player?.play()
        }
        .onDisappear { player?.pause() }
    }
}

// MARK: - Document export picker (Save to Files)

private struct DocumentExportPicker: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
}

// MARK: - Share sheet

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - URL: Identifiable for fullScreenCover

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
