import AppKit
import Testing
@testable import ClipboardFeature

@MainActor
struct ClipboardTests {
    @Test func historyMovesDuplicatesToTheFrontAndStaysBounded() {
        var history = ClipboardHistory(limit: 2)
        history.insert(.text("a"))
        history.insert(.text("b"))
        history.insert(.text("a"))
        #expect(history.items.map(\.content) == [.text("a"), .text("b")])
        history.insert(.text("c"))
        #expect(history.items.map(\.content) == [.text("c"), .text("a")])
    }

    @Test func capturesTextButNeverConcealedContent() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let module = ClipboardModule(pasteboard: pasteboard)

        pasteboard.clearContents()
        pasteboard.setString("hello", forType: .string)
        module.captureIfChanged()
        #expect(module.history.items.map(\.content) == [.text("hello")])

        pasteboard.clearContents()
        pasteboard.setString("secret", forType: .string)
        pasteboard.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        module.captureIfChanged()
        #expect(module.history.items.count == 1)
    }

    @Test func historyDropsTheOldestItemsToSaveMemory() {
        var history = ClipboardHistory(limit: 10, maximumBytes: 100)
        history.insert(.image(Data(repeating: 1, count: 60)))
        history.insert(.image(Data(repeating: 2, count: 60)))
        #expect(history.items.map(\.content) == [.image(Data(repeating: 2, count: 60))])
        // One item larger than the limit is still worth keeping.
        history.insert(.image(Data(repeating: 3, count: 200)))
        #expect(history.items.count == 1)
    }
}

@MainActor
struct ClipboardSectionTests {
    @Test func sectionsFollowWhatWasCopied() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let module = ClipboardModule(pasteboard: pasteboard)
        func copy(_ object: any NSPasteboardWriting) {
            pasteboard.clearContents()
            pasteboard.writeObjects([object])
            module.captureIfChanged()
        }
        copy("text" as NSString)
        #expect(module.section == .text)
        #expect(module.sections == [.text, .images])
        copy(URL(filePath: "/tmp/photo.heic") as NSURL)
        #expect(module.section == .images)
        copy(URL(filePath: "/tmp/report.pdf") as NSURL)
        #expect(module.section == .files)
        #expect(module.sections == [.text, .images, .files])
        module.section = .text
        #expect(module.items.map(\.content) == [.text("text")])
    }
}
