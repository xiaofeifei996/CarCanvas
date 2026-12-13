import SwiftUI
import PhotosUI
import ImageIO
import UIKit

@main
struct CarCanvasApp: App {
    var body: some Scene { WindowGroup { LocalHome() } }
}

private struct SourcePhoto: Identifiable {
    let id = UUID()
    let image: CGImage
}

@MainActor
private struct LocalHome: View {
    @State private var choice: PhotosPickerItem?
    @State private var source: SourcePhoto?
    @State private var editing: SourcePhoto?
    @State private var result: UIImage?
    @State private var loading = false
    @State private var error = false
    @State private var appeared = false
    private let bundle = Bundle.main
    private var status: String {
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let sha = bundle.object(forInfoDictionaryKey: "BuildCommit") as? String ?? "?"
        return "Canvas 16 · 3.0.1 (\(build)) · \(sha.prefix(7))\niOS \(UIDevice.current.systemVersion) · \(bundle.bundleIdentifier ?? "?")"
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let result {
                        Image(uiImage: result).resizable().scaledToFit().frame(maxHeight: 320)
                            .frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 12))
                        let share = Image(uiImage: result)
                        ShareLink(item: share, preview: SharePreview("Canvas 16", image: share)) {
                            Label("分享裁剪结果", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 40)).foregroundColor(.accentColor)
                            Text("选择一张照片，预览壁纸效果").font(.subheadline).foregroundColor(.secondary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 36)
                    }
                    PhotosPicker(selection: $choice, matching: .images) {
                        Label("选择照片", systemImage: "photo")
                    }.disabled(loading)
                    if loading { ProgressView("读取照片…") }
                    if let source {
                        Button { editing = source } label: { Label("裁剪照片", systemImage: "crop") }.disabled(loading)
                    }
                } footer: {
                    Text("照片仅在本机处理。默认尺寸为 1920 × 1080，可在裁剪页调整。本版不会访问或修改 CarPlay 壁纸。")
                }
                Section("启动诊断") {
                    if appeared { Label("已进入主界面", systemImage: "checkmark.circle.fill").foregroundColor(.green) }
                    Text(status).font(.caption.monospaced()).textSelection(.enabled)
                    ShareLink(item: status) { Label("分享版本信息", systemImage: "doc.on.doc") }
                }
            }.navigationTitle("Canvas 16")
        }
        .onAppear { appeared = true }
        .task(id: choice) {
            guard let selected = choice else { return }
            loading = true
            defer { loading = false; choice = nil }
            do {
                guard let data = try await selected.loadTransferable(type: Data.self),
                      let image = await Self.thumbnail(data) else { error = true; return }
                guard !Task.isCancelled else { return }
                let photo = SourcePhoto(image: image)
                source = photo; result = nil; editing = photo
            } catch { self.error = true }
        }
        .alert("无法读取照片，请换一张重试。", isPresented: $error) { Button("好") {} }
        .fullScreenCover(item: $editing) { photo in
            PhotoCropView(image: photo.image, targetPixelSize: CGSize(width: 1920, height: 1080)) { center, size, zoom in
                result = Self.render(photo.image, center, size, zoom)
            }
        }
    }
    nonisolated private static func thumbnail(_ data: Data) async -> CGImage? {
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 4096]
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }
    private static func render(_ image: CGImage, _ center: CGPoint, _ size: CGSize, _ zoom: CGFloat) -> UIImage {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let scale = max(size.width / w, size.height / h) * zoom
        let rect = CGRect(x: size.width / 2 - center.x * w * scale, y: size.height / 2 - center.y * h * scale,
                          width: w * scale, height: h * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in UIImage(cgImage: image).draw(in: rect) }
    }
}
