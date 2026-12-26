import AVFoundation
import DeskWebCore
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Opção de fotos e vídeos: arrastar arquivos ou pastas, ver as miniaturas e tirar da lista.
struct MediaField: View {
    let label: String
    @Binding var paths: [String]
    @State private var isTargeted = false

    private var folders: [String] { paths.filter(MediaFiles.isFolder) }
    private var files: [String] { paths.filter { !MediaFiles.isFolder($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(label)
                Spacer()
                Button("Adicionar arquivos…") { choose(folders: false) }
                Button("Adicionar pasta…") { choose(folders: true) }
            }
            .controlSize(.small)
            ForEach(folders, id: \.self) { folder in
                HStack(spacing: 8) {
                    Image(systemName: "folder").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: "\((folder as NSString).lastPathComponent) · \(MediaFiles.expand([folder]).count)")
                        Text("O que entrar nesta pasta aparece aqui sozinho.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Deixar de acompanhar") { remove(folder) }.controlSize(.small)
                }
                .help(folder)
            }
            if !files.isEmpty {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                        ForEach(files, id: \.self) { file in
                            MediaThumbnail(path: file) { remove(file) }
                        }
                    }
                }
                .frame(maxHeight: 230)
            }
            VStack(spacing: 3) {
                Text("Arraste fotos, vídeos ou uma pasta para cá")
                Text(verbatim: "JPG, PNG, WebP, GIF, HEIC · MP4, MOV").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: paths.isEmpty ? 120 : 56)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(isTargeted ? 0.12 : 0.02)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.5),
                                                                     style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in add(urls) } isTargeted: { isTargeted = $0 }
    }

    @discardableResult
    private func add(_ urls: [URL]) -> Bool {
        let new = urls.filter(\.isFileURL).map(\.standardizedFileURL.path).filter {
            !paths.contains($0) && (MediaFiles.isMedia($0) || MediaFiles.isFolder($0))
        }
        paths += new
        return !new.isEmpty
    }

    private func remove(_ path: String) { paths.removeAll { $0 == path } }

    private func choose(folders: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = !folders
        panel.canChooseDirectories = folders
        panel.allowsMultipleSelection = true
        if !folders { panel.allowedContentTypes = MediaFiles.extensions.compactMap { UTType(filenameExtension: $0) } }
        guard panel.runModal() == .OK else { return }
        add(panel.urls)
    }
}

private struct MediaThumbnail: View {
    let path: String
    let onRemove: () -> Void
    @State private var image: CGImage?
    @State private var duration: String?

    private var name: String { (path as NSString).lastPathComponent }
    private var isMissing: Bool { !FileManager.default.fileExists(atPath: path) }

    var body: some View {
        Color.primary.opacity(0.08)
            .aspectRatio(16 / 10, contentMode: .fit)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                } else if isMissing {
                    Text("Não encontrado").font(.caption).foregroundStyle(.secondary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                if let duration {
                    Text(verbatim: duration).font(.caption2.monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.black.opacity(0.65), in: Capsule()).padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.65))
                }
                .buttonStyle(.plain)
                .padding(5)
                .accessibilityLabel(Text("Tirar \(name) da lista"))
            }
            .help(path)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: name))
            .task(id: path) { await load() }
    }

    private func load() async {
        let url = URL(fileURLWithPath: path)
        guard MediaFiles.isVideo(path) else {
            image = await Task.detached { Self.photo(url) }.value
            return
        }
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 320)
        image = try? await generator.image(at: .zero).image // sem imagem: fica o quadro vazio
        if let seconds = try? await asset.load(.duration).seconds, seconds.isFinite {
            duration = String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
        }
    }

    private nonisolated static func photo(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 320,
        ] as CFDictionary)
    }
}
