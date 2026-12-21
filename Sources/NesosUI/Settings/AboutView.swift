import SwiftUI

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 12) {
            Capsule()
                .fill(.black)
                .frame(width: 96, height: 30)
                .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
                .shadow(radius: 6, y: 3)
            Text("Nesos").font(.largeTitle.bold())
            Text("Version \(version)").foregroundStyle(.secondary)
            Text("A Dynamic Island for the Mac notch.")
            Link("Source code", destination: URL(string: "https://github.com/0xS4cha/nesos")!)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
