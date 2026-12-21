import AppKit
import SwiftUI

struct Icon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.16, green: 0.13, blue: 0.32), Color(red: 0.04, green: 0.04, blue: 0.07)],
                    startPoint: .top, endPoint: .bottom))
            RadialGradient(
                colors: [Color(red: 0.98, green: 0.33, blue: 0.62).opacity(0.55), .clear],
                center: UnitPoint(x: 0.5, y: 0.56), startRadius: 0, endRadius: 360)
                .clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous))
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 3)

            Capsule()
                .fill(.black)
                .frame(width: 560, height: 168)
                .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 3))
                .overlay {
                    HStack {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(LinearGradient(
                                colors: [Color(red: 1, green: 0.42, blue: 0.55), Color(red: 0.55, green: 0.32, blue: 1)],
                                startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 100, height: 100)
                        Spacer()
                        HStack(alignment: .center, spacing: 14) {
                            ForEach(Array([46.0, 92, 64, 104, 56].enumerated()), id: \.offset) { _, height in
                                Capsule()
                                    .fill(Color(red: 1, green: 0.45, blue: 0.68))
                                    .frame(width: 16, height: height)
                            }
                        }
                    }
                    .padding(.horizontal, 36)
                }
                .shadow(color: Color(red: 0.98, green: 0.33, blue: 0.62).opacity(0.45), radius: 40, y: 12)
                .offset(y: -40)
        }
        .frame(width: 824, height: 824)
        .frame(width: 1024, height: 1024)
    }
}

let output = URL(filePath: CommandLine.arguments[1])
MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = 1
    guard let image = renderer.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: output)
}
