/// Run by make-dmg-background.sh. The icons go on it: see dmg-settings.py for their places.
import AppKit
import SwiftUI

struct DmgBackground: View {
    static let size = CGSize(width: 660, height: 440)
    static let paper = Color(red: 0xF6 / 255, green: 0xF4 / 255, blue: 0xEF / 255)
    static let ink = Color(red: 0x14 / 255, green: 0x12 / 255, blue: 0x1F / 255)

    var body: some View {
        ZStack {
            Self.paper
            VStack(spacing: 5) {
                Text(verbatim: "Drag Nesos into Applications").font(.system(size: 27, weight: .semibold))
                Text(verbatim: "Glisse Nesos dans Applications  ·  Arrastra Nesos a Aplicaciones")
                    .font(.system(size: 13)).opacity(0.65)
            }
            .position(x: 330, y: 62)

            Arrow().stroke(Self.ink, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                .frame(width: 118, height: 46)
                .position(x: 330, y: 214)

            VStack(spacing: 4) {
                Text(verbatim: "Then open it from Applications, not from this window.").font(.system(size: 14, weight: .medium))
                Text(verbatim: "Ouvre-le ensuite depuis Applications  ·  Después ábrelo desde Aplicaciones")
                    .font(.system(size: 12)).opacity(0.65)
            }
            .position(x: 330, y: 382)
        }
        .foregroundStyle(Self.ink)
        .frame(width: Self.size.width, height: Self.size.height)
    }
}

private struct Arrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.move(to: CGPoint(x: rect.maxX - 23, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX - 23, y: rect.maxY))
        return path
    }
}

let folder = URL(filePath: CommandLine.arguments[1])
MainActor.assumeIsolated {
    for scale in [1, 2] {
        let renderer = ImageRenderer(content: DmgBackground())
        renderer.scale = CGFloat(scale)
        guard let image = renderer.cgImage else { fatalError("render failed") }
        let rep = NSBitmapImageRep(cgImage: image)
        // Points, not pixels: this is how Finder knows the large one is for Retina screens.
        rep.size = DmgBackground.size
        try! rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: "\(scale)x.png"))
    }
}
