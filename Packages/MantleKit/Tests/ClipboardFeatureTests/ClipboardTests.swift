import AppKit
import MantleCore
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
        #expect(module.sections == [.text, .images, .colors])
        copy(URL(filePath: "/tmp/photo.heic") as NSURL)
        #expect(module.section == .images)
        copy(URL(filePath: "/tmp/report.pdf") as NSURL)
        #expect(module.section == .files)
        #expect(module.sections == [.text, .images, .colors, .files])
        module.section = .text
        #expect(module.items.map(\.content) == [.text("text")])
    }
}

@MainActor
struct ClipboardKeyboardTests {
    private func module(copying texts: [String]) -> (ClipboardModule, NSPasteboard) {
        let pasteboard = NSPasteboard.withUniqueName()
        let module = ClipboardModule(pasteboard: pasteboard)
        for text in texts {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            module.captureIfChanged()
        }
        return (module, pasteboard)
    }

    @Test func arrowsMoveBetweenItemsAndSections() {
        let (module, pasteboard) = module(copying: ["#FF9500", "b", "a"])
        defer { pasteboard.releaseGlobally() }
        module.setKeyboardActive(true)
        let texts = module.items.map(\.id)
        #expect(module.highlighted == texts[0])
        #expect(!module.handle(.up))
        #expect(module.highlighted == texts[0])
        #expect(!module.handle(.down))
        #expect(!module.handle(.down))
        #expect(module.highlighted == texts[1])

        _ = module.handle(.right)
        #expect(module.section == .images && module.highlighted == nil)
        #expect(!module.handle(.confirm))
        _ = module.handle(.right)
        _ = module.handle(.right)
        #expect(module.section == .colors && module.highlighted == module.items.first?.id)
        _ = module.handle(.left)
        _ = module.handle(.left)
        #expect(module.section == .text)
        module.setKeyboardActive(false)
        #expect(module.highlighted == nil)
    }

    @Test func returnCopiesAndDeleteMovesOn() {
        let (module, pasteboard) = module(copying: ["c", "b", "a"])
        defer { pasteboard.releaseGlobally() }
        module.setKeyboardActive(true)
        _ = module.handle(.delete)
        #expect(module.items.map(\.content) == [.text("b"), .text("c")])
        _ = module.handle(.down)
        #expect(module.handle(.confirm))
        #expect(pasteboard.string(forType: .string) == "c")
    }

    @Test func includesWhatWasJustCopied() {
        let (module, pasteboard) = module(copying: ["old"])
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("new", forType: .string)
        module.setKeyboardActive(true)
        #expect(module.items.first?.content == .text("new"))
        #expect(module.highlighted == module.items.first?.id)
    }

    @Test func onlyNewCopiesChangeTheSection() {
        let (module, pasteboard) = module(copying: ["a"])
        defer { pasteboard.releaseGlobally() }
        func copy(_ text: String) {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            module.captureIfChanged()
        }
        module.section = .images
        copy("a")
        #expect(module.section == .images)
        module.setKeyboardActive(true)
        module.section = .images
        copy("b")
        #expect(module.section == .images)
        module.setKeyboardActive(false)
        copy("c")
        #expect(module.section == .text)
    }

    @Test func opensOnTheLatestCopy() {
        let (module, pasteboard) = module(copying: ["a"])
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setData(Data([1]), forType: .png)
        module.setKeyboardActive(true)
        #expect(module.section == .images && module.highlighted == module.items.first?.id)
        // Also after looking elsewhere without copying anything.
        _ = module.handle(.left)
        module.setKeyboardActive(false)
        module.setKeyboardActive(true)
        #expect(module.section == .images)
    }

    @Test func clearLeavesOtherSections() {
        let (module, pasteboard) = module(copying: ["#FF9500", "a"])
        defer { pasteboard.releaseGlobally() }
        module.clearSection()
        #expect(module.history.items.map(\.content) == [.text("#FF9500")])
    }
}

struct ClipboardColorTests {
    @Test(arguments: ["#f00", "#FF0000", " #ff0000ff\n", "rgb(255, 0, 0)", "rgba(255 0 0 / 100%)", "hsl(0, 100%, 50%)", "hsl(360deg 100% 50%)"])
    func readsRed(_ text: String) {
        #expect(ClipboardColor(text) == ClipboardColor("#ff0000"))
    }

    @Test(arguments: ["#123", "#1234", "#12", "#ff00g0", "ff0000", "red", "rgb(1, 2)", "print(1, 2, 3)", "use #ff0000", "rgb(a, b, c)", "#"])
    func leavesOtherTextAlone(_ text: String) {
        #expect(ClipboardColor(text) == nil)
    }

    @Test func readsGreenAndBlueHues() throws {
        let green = try #require(ClipboardColor("hsl(120, 100%, 25%)"))
        #expect(abs(green.green - 0.5) < 0.001 && green.red < 0.001 && green.blue < 0.001)
        let blue = try #require(ClipboardColor("hsl(-120, 100%, 50%)"))
        #expect(blue.blue > 0.999 && blue.red < 0.001)
    }
}
