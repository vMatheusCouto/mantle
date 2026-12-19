import AppKit
import MantleCore
import SwiftUI
import UniformTypeIdentifiers

/// Receives files let go on the notch or on the bar below it.
struct FileDropDelegate: DropDelegate {
    let model: NotchModel
    let canvasWidth: CGFloat
    let acceptsFiles: Bool
    let receive: (_ urls: [URL], _ target: FileDropModel.Target) -> Void

    func validateDrop(info: DropInfo) -> Bool { acceptsFiles && info.hasItemsConforming(to: [.fileURL]) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let location = CGPoint(x: info.location.x - canvasWidth / 2, y: info.location.y)
        if model.presentation == .expanded, model.drop.isFromDock {
            model.drop.movedFromDock(to: location, panelHeight: model.bodySize.height)
        } else if model.presentation != .expanded || model.drop.isFromOutside {
            model.drop.moved(
                to: location,
                closed: model.geometry.notchRect.size,
                notchHeight: model.geometry.notchRect.height,
                isReadable: true
            )
        }
        return DropProposal(operation: .copy)
    }

    func dropExited(info: DropInfo) { model.drop.exited() }

    func performDrop(info: DropInfo) -> Bool {
        let urls = NSPasteboard.draggedFiles
        guard !urls.isEmpty else { return false }
        let isFromDock = model.drop.isFromDock
        let target = model.presentation == .files || isFromDock ? model.drop.dropped() : .keep
        // Files that are already here fly back to their place.
        if isFromDock, target == .keep { return false }
        receive(urls, target)
        return true
    }
}

extension NSPasteboard {
    /// Reading the files here is also what grants access to them.
    static var draggedFiles: [URL] {
        NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
}
