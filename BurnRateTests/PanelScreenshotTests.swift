#if DEBUG && compiler(>=6.2)
import AppKit
import SwiftUI
import Testing
@testable import BurnRate

@MainActor
struct PanelScreenshotTests {
    @Test func renderPanelScreenshots() throws {
        let screens: [(String, PanelLocation)] = [
            ("list", .active), ("add-search", .search), ("edit", .edit("chatgpt")),
            ("settings", .settings), ("top-ups", .topups("openrouter"))
        ]

        for (name, location) in screens {
            let renderer = ImageRenderer(content: PanelPreview(location: location))
            renderer.scale = 2
            renderer.proposedSize = ProposedViewSize(width: PanelStyle.width, height: nil)
            let image = try #require(renderer.cgImage)
            #expect(image.width == 576)
            if location.isList {
                #expect(image.height >= 160 && image.height < 1032)
            } else {
                #expect(image.height == 1032)
            }
            let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            Attachment.record(data, named: "\(name).png")
        }
    }
}
#endif
