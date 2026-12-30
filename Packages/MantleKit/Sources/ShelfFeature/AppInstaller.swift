import AppKit
import os

/// Asks Finder to put apps in the Applications folder. An app copied by Mantle
/// itself would be marked by its sandbox, and macOS may refuse to open it.
public enum AppInstaller {
    enum Problem: Error, Equatable {
        case notAllowed, cancelled, exists, isOpen, noApp
        case finder(Int)
    }

    static let applications = URL(filePath: "/Applications", directoryHint: .isDirectory)

    static func isDisk(_ file: URL) -> Bool { file.pathExtension.lowercased() == "dmg" }

    /// One app that is not in the Applications folder yet, or the disk image of one.
    static func canInstall(_ files: [URL]) -> Bool {
        guard files.count == 1, let app = files.first?.standardizedFileURL, isDisk(app) || app.pathExtension.lowercased() == "app" else { return false }
        return ![applications.path, "/System"].contains { app.path.hasPrefix($0 + "/") }
    }

    /// macOS asks the person the first time.
    @concurrent @discardableResult public static func requestPermission() async -> Bool {
        let finder = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
        guard let address = finder.aeDesc else { return false }
        return AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, true) == noErr
    }

    /// - Parameter replaces: Moves an app of the same name to the Trash first.
    static func install(_ app: URL, in folder: URL = applications, replaces: Bool = false) async throws -> URL {
        let target = folder.appending(path: app.lastPathComponent, directoryHint: .isDirectory).standardizedFileURL
        let exists = FileManager.default.fileExists(atPath: target.path)
        if exists {
            guard await !isOpen(target) else { throw Problem.isOpen }
            guard replaces else { throw Problem.exists }
        }
        guard await requestPermission() else { throw Problem.notAllowed }
        if exists { try await ask("delo") { NSAppleEventDescriptor(fileURL: target) } }
        do {
            try await ask("clon", to: folder) { NSAppleEventDescriptor(fileURL: app) }
        } catch Problem.cancelled where exists {
            // The old one is gone by now, which should be said.
            throw Problem.finder(-128)
        }
        guard FileManager.default.fileExists(atPath: target.path) else { throw Problem.finder(0) }
        return target
    }

    /// Opens a disk image, unless it already is.
    static func open(_ image: URL) async throws -> (volume: URL, isNew: Bool) {
        if let volume = await volume(of: image) { return (volume, false) }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        _ = try await NSWorkspace.shared.open(image, configuration: configuration)
        // A large one is checked by macOS first, which may also ask something.
        for _ in 0..<240 {
            try await Task.sleep(for: .milliseconds(500))
            if let volume = await volume(of: image) { return (volume, true) }
        }
        throw Problem.finder(0)
    }

    /// From inside the sandbox, macOS would only hide the disk and keep the image in use.
    static func eject(_ volume: URL, of image: URL) async {
        for attempt in 0..<8 {
            // Something may still be reading it, right after the copy.
            if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
            let byName = attempt % 2 == 1 && hasOwnName(volume)
            do {
                try await ask("ejct", suite: "fndr") { byName ? disk(volume) : NSAppleEventDescriptor(fileURL: volume) }
            } catch {
                logger.notice("eject \(attempt) by name \(byName): \(String(describing: error), privacy: .public)")
            }
            if await self.volume(of: image) != volume { return }
        }
    }

    /// Closes the window Finder opens for a new disk, which looks like something is left to do.
    static func closeWindow(of volume: URL) async {
        guard hasOwnName(volume) else { return }
        _ = try? await ask("clos") { specifier("prop", form: "prop", NSAppleEventDescriptor(typeCode: code("cwnd")), of: disk(volume)) }
    }

    private static let logger = Logger(subsystem: "io.github.vmatheuscouto.Mantle", category: "install")

    private static func disk(_ volume: URL) -> NSAppleEventDescriptor {
        specifier("cdis", form: "name", NSAppleEventDescriptor(string: volume.lastPathComponent), of: .null())
    }

    /// Finder goes by the name, which two disks may share.
    private static func hasOwnName(_ volume: URL) -> Bool {
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeNameKey]) ?? []
        return volumes.count { (try? $0.resourceValues(forKeys: [.volumeNameKey]))?.volumeName == volume.lastPathComponent } == 1
    }

    @concurrent static func volume(of image: URL) async -> URL? {
        let process = Process(), output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = ["info", "-plist"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let path = image.resolvingSymlinksInPath().path
        for disk in list?["images"] as? [[String: Any]] ?? [] {
            guard let file = disk["image-path"] as? String, URL(filePath: file).resolvingSymlinksInPath().path == path else { continue }
            let parts = disk["system-entities"] as? [[String: Any]] ?? []
            return parts.lazy.compactMap { $0["mount-point"] as? String }.first.map { URL(filePath: $0, directoryHint: .isDirectory) }
        }
        return nil
    }

    /// The only app on a disk. The sandbox keeps Mantle from looking by itself.
    static func app(on volume: URL) async throws -> URL {
        let items = try await ask("getd") { specifier("prop", form: "prop", NSAppleEventDescriptor(typeCode: code("pURL")), of: specifier(
            "appf", form: "indx", NSAppleEventDescriptor(descriptorType: code("abso"), data: withUnsafeBytes(of: code("all ")) { Data($0) }) ?? .null(),
            of: disk(volume)
        )) }
        // Another disk may have the same name.
        let apps = items.compactMap(URL.init(string:)).filter { $0.path.hasPrefix(volume.path + "/") }
        guard apps.count == 1 else { throw Problem.noApp }
        return apps[0]
    }

    private static func specifier(_ kind: String, form: String, _ key: NSAppleEventDescriptor, of container: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(kind)), forKeyword: code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: code("form"))
        record.setDescriptor(key, forKeyword: code("seld"))
        record.setDescriptor(container, forKeyword: code("from"))
        return record.coerce(toDescriptorType: code("obj ")) ?? record
    }

    @MainActor private static func isOpen(_ app: URL) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.standardizedFileURL.path == app.path }
    }

    @discardableResult
    private static func ask(_ command: String, suite: String = "core", to folder: URL? = nil, _ object: @escaping @Sendable () -> NSAppleEventDescriptor) async throws -> [String] {
        // A large app takes minutes, which would hold up everything else that is concurrent.
        try await withCheckedThrowingContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(with: Result { try send(command, suite: suite, object(), to: folder) })
            }
        }
    }

    private static func send(_ command: String, suite: String, _ object: NSAppleEventDescriptor, to folder: URL?) throws -> [String] {
        let event = NSAppleEventDescriptor(
            eventClass: code(suite), eventID: code(command), targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder"),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(object, forKeyword: code("----"))
        if let folder { event.setParam(NSAppleEventDescriptor(fileURL: folder), forKeyword: code("insh")) }
        let status: Int
        var result = NSAppleEventDescriptor.null()
        do {
            // Finder may ask for a password.
            let reply = try event.sendEvent(options: [.waitForReply, .canInteract], timeout: 1800)
            status = Int(reply.paramDescriptor(forKeyword: code("errn"))?.int32Value ?? 0)
            result = reply.paramDescriptor(forKeyword: code("----")) ?? result
        } catch {
            status = (error as NSError).code
        }
        switch status {
        case 0:
            guard result.numberOfItems > 0 else { return [result.stringValue].compactMap(\.self) }
            return (1...result.numberOfItems).compactMap { result.atIndex($0)?.stringValue }
        case -1743: throw Problem.notAllowed
        case -128: throw Problem.cancelled
        default: throw Problem.finder(status)
        }
    }

    private static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
