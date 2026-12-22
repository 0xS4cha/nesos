import AppKit
import SwiftUI

struct AboutView: View {
    @State private var appeared = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .scaleEffect(appeared ? 1 : 0.8)
                .opacity(appeared ? 1 : 0)
            VStack(spacing: 4) {
                Text("Nesos").font(.largeTitle.bold())
                Text("Version \(version)").foregroundStyle(.secondary)
            }
            Text("A live island in your Mac's notch.")
            HStack(spacing: 12) {
                Link("Source code", destination: URL(string: "https://github.com/0xS4cha/nesos")!)
                Text(verbatim: "·").foregroundStyle(.tertiary)
                Link("Report a bug", destination: URL(string: "https://github.com/0xS4cha/nesos/issues/new/choose")!)
            }
            .font(.callout)
            Text(verbatim: "GPL-3.0")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(IslandAnimation.open.delay(0.05)) { appeared = true }
        }
    }
}
