import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct ServiceIcon: View {
    var key: String?
    var name: String
    var size: CGFloat = 20
    var imageData: Data?

    var body: some View {
        let radius: CGFloat = size == 20 ? 7 : size == 28 ? 9 : 11
        let artSize: CGFloat = size == 20 ? 16 : size == 28 ? 24 : 28
        Group {
            if let imageData, let image = NSImage(data: imageData) {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(.rect(cornerRadius: radius))
            } else if let key, key.hasPrefix("emoji:") {
                Text(key.dropFirst(6)).font(.system(size: size == 20 ? 14 : size == 28 ? 18 : 22))
                    .frame(width: size, height: size)
                    .background(PanelStyle.field, in: .rect(cornerRadius: radius))
                    .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(PanelStyle.divider))
            } else if let key, NSImage(named: key) != nil {
                Image(key).resizable().scaledToFit().frame(width: artSize, height: artSize)
            } else {
                let hue = Double(abs(Int(name.utf16.reduce(Int32(0)) { $0 &* 31 &+ Int32($1) })) % 360) / 360
                Text(name.prefix(1).uppercased())
                    .font(.system(size: size == 20 ? 10 : size == 28 ? 12 : 14, weight: .semibold))
                    .foregroundStyle(Color(hue: hue, saturation: 0.62, brightness: 0.51))
                    .frame(width: size, height: size)
                    .background(Color(hue: hue, saturation: 0.043, brightness: 0.961), in: .rect(cornerRadius: radius))
                    .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(PanelStyle.divider))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    static func importImage(from url: URL) throws -> Data {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 128
        ]
        let png = NSMutableData()
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileReadCorruptFile) }
        CGImageDestinationAddImage(destination, thumbnail, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileReadCorruptFile) }
        return png as Data
    }
}
