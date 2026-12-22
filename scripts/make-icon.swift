/// Run by make-icon.sh, together with NesosMark.swift.
struct AppIcon: View {
    static let paper = Color(red: 0xF6 / 255, green: 0xF4 / 255, blue: 0xEF / 255)
    static let ink = Color(red: 0x14 / 255, green: 0x12 / 255, blue: 0x1F / 255)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous).fill(Self.paper).frame(width: 824, height: 824)
            NesosMark().fill(Self.ink)
                .frame(width: NesosMark.bounds.width, height: NesosMark.bounds.height)
                .position(x: NesosMark.bounds.midX, y: NesosMark.bounds.midY)
        }
        .frame(width: 1024, height: 1024)
    }
}

let output = URL(filePath: CommandLine.arguments[1])
MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: AppIcon())
    renderer.scale = 1
    guard let image = renderer.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: output)
}
