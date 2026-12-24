@testable import FeatureWidgets
import CoreGraphics
import Foundation
import ImageIO
import os
import Testing
import UniformTypeIdentifiers

/// Answers in place of the network.
private nonisolated final class FakeSite: URLProtocol, @unchecked Sendable {
    static let asked = OSAllocatedUnfairLock(initialState: [String]())

    static let picture: Data = {
        let data = NSMutableData()
        let context = CGContext(data: nil, width: 800, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 400))
        let output = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(output, context.makeImage()!, nil)
        CGImageDestinationFinalize(output)
        return data as Data
    }()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        Self.asked.withLock { $0.append(url.absoluteString) }
        func answer(_ status: Int, _ data: Data, _ headers: [String: String] = [:]) {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
        func redirect(to text: String) {
            let next = URLRequest(url: URL(string: text)!)
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": text])!
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
        switch url.lastPathComponent {
        case "ok.png", "twice.png", "late.png": answer(200, Self.picture)
        case "missing.png": answer(404, Self.picture)
        case "page.png": answer(200, Data("<html></html>".utf8))
        case "vector.svg": answer(200, Data("<svg xmlns='http://www.w3.org/2000/svg' width='9' height='9'/>".utf8))
        case "large.png": answer(200, Self.picture + Data(count: WidgetImages.maximumBytes))
        case "announced.png": answer(200, Self.picture, ["Content-Length": "999999999"])
        case "near.png": redirect(to: "https://b.example/ok.png?near")
        case "away.png": redirect(to: "https://evil.example/ok.png?away")
        case "plain.png": redirect(to: "http://a.example/ok.png?plain")
        default: answer(500, Data())
        }
    }
}

@MainActor
struct WidgetImageTests {
    private let hosts: Set<String> = ["a.example", "b.example"]

    private func store() -> WidgetImages {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeSite.self]
        return WidgetImages(session: WidgetImages.makeSession(configuration))
    }

    private func address(_ text: String) -> URL { URL(string: text)! }
    private func asked(_ part: String) -> Int { FakeSite.asked.withLock { $0.count { $0.contains(part) } } }

    @Test func anImageIsKeptSmall() async throws {
        let store = store(), url = address("https://a.example/ok.png")
        #expect(store.image(url, on: hosts) == nil)
        await store.load(url, on: hosts)
        let image = try #require(store.image(url, on: hosts))
        #expect(image.width == WidgetImages.maximumPixels && image.height == WidgetImages.maximumPixels / 2)
        #expect(store.image(url, on: ["b.example"]) == nil, "another widget may not use it")
        store.clear()
        #expect(store.image(url, on: hosts) == nil)
    }

    @Test(arguments: ["missing.png", "page.png", "vector.svg", "large.png", "announced.png", "nothing"])
    func whatIsNotASmallImageIsLeftOut(_ name: String) async {
        let store = store(), url = address("https://a.example/\(name)")
        await store.load(url, on: hosts)
        #expect(asked(name) == 1)
        #expect(store.image(url, on: hosts) == nil)
    }

    @Test func onlyDeclaredSitesAreCalled() async {
        let store = store()
        for text in ["https://evil.example/ok.png?direct", "https://sub.a.example/ok.png?direct", "https://a.example.evil.example/ok.png?direct"] {
            await store.load(address(text), on: hosts)
        }
        await store.load(address("https://a.example/ok.png?direct"), on: [])
        #expect(asked("direct") == 0)

        await store.load(address("https://a.example/near.png"), on: hosts)
        #expect(store.image(address("https://a.example/near.png"), on: hosts) != nil, "a redirection between declared sites")
        for name in ["away.png", "plain.png"] {
            await store.load(address("https://a.example/\(name)"), on: hosts)
            #expect(store.image(address("https://a.example/\(name)"), on: hosts) == nil)
        }
        #expect(asked("?away") == 0 && asked("?plain") == 0)
    }

    @Test func theSameImageIsAskedOnce() async {
        let store = store(), url = address("https://a.example/twice.png"), now = Date.now
        await withTaskGroup { group in
            for _ in 0..<5 { group.addTask { await store.load(url, on: hosts, at: now) } }
        }
        await store.load(url, on: hosts, at: now + 60)
        #expect(asked("twice.png") == 1)
        await store.load(url, on: hosts, at: now + WidgetImages.lifetime + 60)
        #expect(asked("twice.png") == 2)
    }

    @Test func aFailureWaitsBeforeTheNextTry() async {
        let store = store(), url = address("https://a.example/broken"), now = Date.now
        await store.load(url, on: hosts, at: now)
        await store.load(url, on: hosts, at: now + 60)
        #expect(asked("broken") == 1)
        await store.load(url, on: hosts, at: now + WidgetImages.patience + 60)
        #expect(asked("broken") == 2)
    }

    @Test func oldImagesMakeRoom() async {
        let store = store()
        for number in 0...WidgetImages.maximumCount { await store.load(address("https://a.example/ok.png?room\(number)"), on: hosts) }
        #expect(store.image(address("https://a.example/ok.png?room0"), on: hosts) == nil)
        #expect(store.image(address("https://a.example/ok.png?room\(WidgetImages.maximumCount)"), on: hosts) != nil)
    }

    /// The card says where a widget of the gallery may go. A script of the user's own has none.
    @Test func theCardDecides() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nesos-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let card = try #require(WidgetGallery.read(Data(#"{"widgets":[{"id":"a","name":"A","author":"b","description":"c","category":"Other","requires":[],"file":"a.sh","sha256":"\#(String(repeating: "0", count: 64))","contacts":["Cdn.Example"]}]}"#.utf8))?.first)
        let model = WidgetsModel(folder: folder, active: [], installed: ["a.sh": card.sha256, "old.sh": ""], library: .init(cards: ["a.sh": card])) { _ in }
        #expect(model.imageSource(of: "a.sh").hosts == ["cdn.example"])
        #expect(model.imageSource(of: "old.sh").hosts == [], "installed, but nothing declared")
        #expect(model.imageSource(of: "mine.sh").hosts == nil)
    }
}
