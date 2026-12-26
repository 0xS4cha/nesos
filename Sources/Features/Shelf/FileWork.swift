import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Makes new files out of those of the shelf. The originals are never changed.
nonisolated enum FileWork {
    enum ImageFormat: CaseIterable, Sendable {
        case jpeg, png, heic

        var type: UTType {
            switch self {
            case .jpeg: .jpeg
            case .png: .png
            case .heic: .heic
            }
        }

        var name: String {
            switch self {
            case .jpeg: "JPEG"
            case .png: "PNG"
            case .heic: "HEIC"
            }
        }

        fileprivate var pathExtension: String { self == .jpeg ? "jpg" : type.preferredFilenameExtension ?? "" }
    }

    enum Failure: Error, Equatable { case unreadable, cannotWrite, alreadyLight }

    /// The longest side of a lighter picture: sharp on any screen, and enough to print a page.
    static let lightSide = 2560
    private static let lightQuality = 0.72

    // MARK: What is possible

    static func type(of url: URL) -> UTType? {
        (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType ?? UTType(filenameExtension: url.pathExtension)
    }

    /// Not a picture made of lines, nor one that moves: converted, it would lose what makes it.
    static func isPicture(_ url: URL) -> Bool {
        guard let type = type(of: url), type.conforms(to: .image) else { return false }
        return !type.conforms(to: .svg) && !type.conforms(to: .gif)
    }

    static func formats(for url: URL) -> [ImageFormat] {
        guard isPicture(url), let type = type(of: url) else { return [] }
        return ImageFormat.allCases.filter { !type.conforms(to: $0.type) }
    }

    // MARK: Work

    /// One archive for all, next to the first.
    @concurrent
    static func zip(_ urls: [URL]) async throws -> URL {
        guard let first = urls.first else { throw Failure.unreadable }
        let files = FileManager.default
        guard urls.count > 1 else { return try zip(first, named: first.lastPathComponent, nextTo: first) }
        let name = String(localized: "Archive")
        let work = files.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: work) }
        let folder = work.appending(path: name)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        for url in urls {
            // On the same disk, macOS copies without taking more room.
            try files.copyItem(at: url, to: free(folder.appending(path: url.lastPathComponent)))
        }
        return try zip(folder, named: name, nextTo: first)
    }

    private static func zip(_ source: URL, named name: String, nextTo original: URL) throws -> URL {
        // macOS compresses folders by itself for what is sent elsewhere, but gives a file as it is.
        let files = FileManager.default
        let work = files.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: work) }
        var folder = source
        if (try? source.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true {
            folder = work.appending(path: source.deletingPathExtension().lastPathComponent)
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try files.copyItem(at: source, to: folder.appending(path: source.lastPathComponent))
        }
        var problem: NSError?
        var result = Result<URL, any Error>.failure(Failure.unreadable)
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &problem) { archive in
            result = Result { try place(archive, as: name + ".zip", nextTo: original) }
        }
        if let problem { throw problem }
        return try result.get()
    }

    @concurrent
    static func convert(_ url: URL, to format: ImageFormat) async throws -> URL {
        let data = try encoded(url, as: format, quality: 0.9, side: nil)
        return try place(data, as: url.deletingPathExtension().lastPathComponent + "." + format.pathExtension, nextTo: url)
    }

    /// Smaller, in the same format when it compresses well. Returns the share of the weight that is gone.
    @concurrent
    static func lighten(_ url: URL) async throws -> (url: URL, saved: Double) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let before = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, before > 0 else { throw Failure.unreadable }
        let type = type(of: url)
        // Only PNG and HEIC keep a see-through background.
        let format: ImageFormat = type?.conforms(to: .heic) == true ? .heic : hasAlpha(source) ? .png : .jpeg
        let data = try encoded(url, as: format, quality: lightQuality, side: lightSide)
        let saved = 1 - Double(data.count) / Double(before)
        guard saved > 0.05 else { throw Failure.alreadyLight }
        let name = String(localized: "\(url.deletingPathExtension().lastPathComponent) (light)")
        return (try place(data, as: name + "." + format.pathExtension, nextTo: url), saved)
    }

    // MARK: Pictures

    private static func hasAlpha(_ source: CGImageSource) -> Bool {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        return properties?[kCGImagePropertyHasAlpha] as? Bool ?? false
    }

    private static func encoded(_ url: URL, as format: ImageFormat, quality: Double, side: Int?) throws -> Data {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw Failure.unreadable }
        // Turned the right way up, so that no app can show it on its side.
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(width, height), side ?? .max),
        ] as CFDictionary
        guard var image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { throw Failure.unreadable }
        if format == .jpeg, hasAlpha(source) { image = try onWhite(image) }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.type.identifier as CFString, 1, nil) else { throw Failure.cannotWrite }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Failure.cannotWrite }
        return data as Data
    }

    /// JPEG has no transparency: without this, it would turn black.
    private static func onWhite(_ image: CGImage) throws -> CGImage {
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw Failure.cannotWrite }
        let area = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(area)
        context.draw(image, in: area)
        guard let flat = context.makeImage() else { throw Failure.cannotWrite }
        return flat
    }

    // MARK: Places

    /// Beside the original, or in Downloads when its folder is closed to Nesos.
    private static func place(nextTo original: URL, _ write: (URL) throws -> URL) throws -> URL {
        do { return try write(original.deletingLastPathComponent()) } catch { return try write(.downloadsDirectory) }
    }

    private static func place(_ data: Data, as name: String, nextTo original: URL) throws -> URL {
        try place(nextTo: original) { folder in
            let url = free(folder.appending(path: name))
            try data.write(to: url, options: .withoutOverwriting)
            return url
        }
    }

    private static func place(_ file: URL, as name: String, nextTo original: URL) throws -> URL {
        try place(nextTo: original) { folder in
            let url = free(folder.appending(path: name))
            try FileManager.default.copyItem(at: file, to: url)
            return url
        }
    }

    /// The same name with a number, when it is taken.
    static func free(_ url: URL) -> URL {
        let name = url.deletingPathExtension().lastPathComponent, end = url.pathExtension
        var result = url, number = 2
        while FileManager.default.fileExists(atPath: result.path) {
            result = url.deletingLastPathComponent().appending(path: "\(name) \(number)" + (end.isEmpty ? "" : ".\(end)"))
            number += 1
        }
        return result
    }
}
