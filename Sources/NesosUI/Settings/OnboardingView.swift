import NesosKit
import SwiftUI

public struct OnboardingView: View {
    let host: FeatureHost
    let finish: () -> Void
    @State private var step = 0

    public init(host: FeatureHost, finish: @escaping () -> Void) {
        self.host = host
        self.finish = finish
    }

    public var body: some View {
        VStack(spacing: 0) {
            Group {
                if step == 0 {
                    welcome
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Permissions").font(.title2.bold())
                        Text("Allow what you want now; you can change it later in Settings › Permissions.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .top], 24)
                    PermissionsView(host: host)
                }
            }
            .frame(maxHeight: .infinity)
            .transition(.push(from: .trailing))
            Divider()
            HStack {
                if step == 1 {
                    Button("Back") { withAnimation { step = 0 } }
                }
                Spacer()
                Button(step == 0 ? "Continue" : "Done") {
                    if step == 0 {
                        withAnimation { step = 1 }
                    } else {
                        finish()
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 520, height: 520)
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(.black)
                .frame(width: 140, height: 38)
                .overlay {
                    HStack {
                        Image(systemName: "music.note").foregroundStyle(.pink)
                        Spacer()
                        Image(systemName: "waveform").foregroundStyle(.pink)
                    }
                    .padding(.horizontal, 14)
                }
                .shadow(radius: 8, y: 4)
            Text("Welcome to Nesos").font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 12) {
                Tip(symbol: "cursorarrow.rays", text: "Hover the notch to open the island, or click it if you prefer.")
                Tip(symbol: "hand.draw", text: "Swipe up on it with two fingers to hide an activity, down to bring it back.")
                Tip(symbol: "doc.on.doc", text: "Drag files onto the notch to keep them on the shelf or AirDrop them.")
                Tip(symbol: "gearshape", text: "Choose features, their order and the look from the menu bar icon.")
            }
            .frame(maxWidth: 380, alignment: .leading)
        }
        .padding(24)
    }
}

private struct Tip: View {
    let symbol: String
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.tint).frame(width: 26)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
