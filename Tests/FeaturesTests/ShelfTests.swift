import AppKit
@testable import FeatureShelf
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@MainActor
struct ShelfTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "nesos.tests.\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Noise, which compresses badly, on a clear or an opaque background.
    private func picture(_ name: String, width: Int = 3200, height: Int = 1600, isClear: Bool = false, orientation: Int = 1) throws -> URL {
        let alpha: CGImageAlphaInfo = isClear ? .premultipliedLast : .noneSkipLast
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue))
        for index in 0..<900 {
            context.setFillColor(CGColor(red: Double(index % 7) / 7, green: Double(index % 11) / 11, blue: Double(index % 13) / 13, alpha: 1))
            context.fill(CGRect(x: index * 37 % width, y: 200 + index * 53 % (height - 200), width: 60, height: 40))
        }
        let url = folder.appending(path: name)
        let type = try #require(FileWork.type(of: url))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), [
            kCGImageDestinationLossyCompressionQuality: 1, kCGImagePropertyOrientation: orientation,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 45.7, kCGImagePropertyGPSLatitudeRef: "N"],
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    private func properties(_ url: URL) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    private func size(_ url: URL) throws -> [Int?] {
        let properties = try properties(url)
        return [properties[kCGImagePropertyPixelWidth] as? Int, properties[kCGImagePropertyPixelHeight] as? Int]
    }

    @Test func aLighterPictureLeavesTheOriginalAlone() async throws {
        let photo = try picture("photo.jpg")
        let before = try Data(contentsOf: photo)
        let (light, saved) = try await FileWork.lighten(photo)
        #expect(saved > 0.1 && light.deletingLastPathComponent().lastPathComponent == folder.lastPathComponent)
        #expect(try size(light) == [2560, 1280])
        #expect(try properties(light)[kCGImagePropertyGPSDictionary] == nil, "nor does it tell where")
        #expect(try Data(contentsOf: photo) == before)
        try FileManager.default.removeItem(at: folder)
    }

    @Test func aLightPictureIsNotMadeAgain() async throws {
        let small = try picture("small.jpg", width: 400, height: 300)
        let light = try await FileWork.lighten(small).url
        await #expect(throws: FileWork.Failure.alreadyLight) { try await FileWork.lighten(light) }
        try FileManager.default.removeItem(at: folder)
    }

    @Test func aClearBackgroundTurnsWhiteInJPEGAndStaysClearElsewhere() async throws {
        let logo = try picture("logo.png", width: 600, height: 400, isClear: true)
        let jpeg = try await FileWork.convert(logo, to: .jpeg)
        let pixel = try #require(NSBitmapImageRep(data: Data(contentsOf: jpeg))?.colorAt(x: 300, y: 390)?.usingColorSpace(.sRGB))
        #expect(pixel.redComponent > 0.97 && pixel.greenComponent > 0.97 && pixel.blueComponent > 0.97)
        let heic = try await FileWork.convert(logo, to: .heic)
        #expect(try properties(heic)[kCGImagePropertyHasAlpha] as? Bool == true)
        #expect(FileWork.formats(for: logo) == [.jpeg, .heic] && FileWork.formats(for: jpeg) == [.png, .heic])
        #expect(try await FileWork.convert(logo, to: .jpeg).lastPathComponent == "logo 2.jpg", "nothing is replaced")
        try FileManager.default.removeItem(at: folder)
    }

    @Test func aPhotoOnItsSideIsTurned() async throws {
        let photo = try picture("side.jpg", width: 800, height: 400, orientation: 6)
        #expect(try size(await FileWork.convert(photo, to: .png)) == [400, 800])
        try FileManager.default.removeItem(at: folder)
    }

    @Test func archivesOpen() async throws {
        let one = folder.appending(path: "one.txt"), deep = folder.appending(path: "deep")
        try Data("one".utf8).write(to: one)
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        try Data("two".utf8).write(to: deep.appending(path: "one.txt"))
        for (urls, expected) in [([one], 1), ([one, deep], 2), ([one, deep.appending(path: "one.txt")], 2)] {
            let archive = try await FileWork.zip(urls)
            #expect(archive.pathExtension == "zip" && archive.deletingLastPathComponent().path == folder.path)
            let out = folder.appending(path: UUID().uuidString)
            let unzip = Process()
            unzip.executableURL = URL(filePath: "/usr/bin/ditto")
            unzip.arguments = ["-x", "-k", archive.path, out.path]
            try unzip.run()
            unzip.waitUntilExit()
            let files = try FileManager.default.subpathsOfDirectory(atPath: out.path).filter { $0.hasSuffix(".txt") }
            #expect(files.count == expected, "\(files)")
        }
        try FileManager.default.removeItem(at: folder)
    }

    @Test func whatIsNoPictureIsRefused() async throws {
        let fake = folder.appending(path: "fake.jpg")
        try Data("not a picture".utf8).write(to: fake)
        await #expect(throws: FileWork.Failure.unreadable) { try await FileWork.convert(fake, to: .png) }
        #expect(!FileWork.isPicture(folder.appending(path: "a.svg")) && !FileWork.isPicture(folder.appending(path: "a.gif")))
        try FileManager.default.removeItem(at: folder)
    }
}
