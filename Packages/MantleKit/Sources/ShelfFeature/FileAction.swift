import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Something the notch does with files by itself.
public enum FileAction: String, Sendable, CaseIterable {
    case install, compress, copyPath, toJPEG, toPNG

    /// What makes sense for these files.
    public static func available(for files: [URL]) -> [FileAction] {
        if AppInstaller.canInstall(files) { return [.install, .compress] }
        let types = files.compactMap { UTType(filenameExtension: $0.pathExtension) }
        guard !files.isEmpty, types.count == files.count, types.allSatisfy(pictures.contains) else { return [.compress] }
        return [.compress, types.allSatisfy { $0 == .jpeg } ? .toPNG : .toJPEG]
    }

    private static let pictures: Set<UTType> = [.jpeg, .png, .heic, .heif, .tiff, .bmp, .webP]

    public var title: String {
        switch self {
        case .install: String(localized: "Install")
        case .compress: String(localized: "Compress")
        case .copyPath: String(localized: "Copy Path")
        case .toJPEG: String(localized: "To JPEG")
        case .toPNG: String(localized: "To PNG")
        }
    }

    public var symbolName: String {
        switch self {
        case .install: "arrow.down.app.fill"
        case .compress: "archivebox.fill"
        case .copyPath: "link"
        case .toJPEG, .toPNG: "photo.fill"
        }
    }
}

/// Makes new files and leaves the originals alone.
enum FileMaker {
    struct Failure: Error {}

    /// - Parameter folder: Where the new files go, each in a folder of its own.
    @concurrent static func make(_ action: FileAction, from files: [URL], in folder: URL, archiveName: String) async throws -> [URL] {
        let accessed = files.filter { $0.startAccessingSecurityScopedResource() }
        defer { accessed.forEach { $0.stopAccessingSecurityScopedResource() } }
        switch action {
        case .compress: return [try compress(files, in: folder, archiveName: archiveName)]
        case .toJPEG: return try files.map { try convert($0, to: .jpeg, in: folder) }
        case .toPNG: return try files.map { try convert($0, to: .png, in: folder) }
        case .copyPath, .install: return []
        }
    }

    private static func newFolder(in folder: URL) throws -> URL {
        let url = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func compress(_ files: [URL], in folder: URL, archiveName: String) throws -> URL {
        let manager = FileManager.default
        // Copies on the same disk take no space and no time.
        let stage = try newFolder(in: manager.temporaryDirectory)
        defer { try? manager.removeItem(at: stage) }
        for file in files {
            var copy = stage.appending(path: file.lastPathComponent), number = 2
            while manager.fileExists(atPath: copy.path) {
                let name = file.deletingPathExtension().lastPathComponent + " \(number)"
                copy = stage.appending(path: file.pathExtension.isEmpty ? name : name + "." + file.pathExtension)
                number += 1
            }
            try manager.copyItem(at: file, to: copy)
        }
        let target = try newFolder(in: folder)
        let name = files.count == 1 ? files[0].deletingPathExtension().lastPathComponent : archiveName
        let archive = target.appending(path: name + ".zip")
        let process = Process()
        // Writes the same archives as Finder.
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--sequesterRsrc", stage.path, archive.path]
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw Failure() }
        } catch {
            try? manager.removeItem(at: target)
            throw error
        }
        return archive
    }

    private static func convert(_ file: URL, to type: UTType, in folder: URL) throws -> URL {
        let target = try newFolder(in: folder)
        let result = target.appending(path: file.deletingPathExtension().lastPathComponent).appendingPathExtension(type == .jpeg ? "jpg" : "png")
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), CGImageSourceGetCount(source) > 0,
              let destination = CGImageDestinationCreateWithURL(result as CFURL, type.identifier as CFString, 1, nil) else {
            try? FileManager.default.removeItem(at: target)
            throw Failure()
        }
        // Keeps the date, the rotation and the colors. JPEG has no transparency.
        CGImageDestinationAddImageFromSource(destination, source, 0, [
            kCGImageDestinationLossyCompressionQuality: 0.9,
            kCGImageDestinationBackgroundColor: CGColor(gray: 1, alpha: 1),
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: target)
            throw Failure()
        }
        return result
    }
}
