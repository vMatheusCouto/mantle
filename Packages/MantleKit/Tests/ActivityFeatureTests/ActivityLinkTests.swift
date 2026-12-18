import Foundation
import MantleSDK
import Testing
@testable import ActivityFeature

struct ActivityLinkTests {
    @Test func parsesPostsAndEnds() throws {
        let post = try #require(URL(string: "mantle://activity/post?id=a&title=Hello%20there&symbol=hammer&progress=0.5"))
        #expect(ActivityLink(post) == .post(Activity(id: "a", title: "Hello there", symbolName: "hammer", progress: .determinate(0.5))))
        let end = try #require(URL(string: "mantle://activity/end?id=a"))
        #expect(ActivityLink(end) == .end("a"))
    }

    @Test(arguments: ["mantle://activity/post?title=x", "mantle://other/post?id=a&title=x", "https://activity/end?id=a", "mantle://activity/erase?id=a"])
    func ignoresAnythingElse(_ text: String) throws {
        #expect(ActivityLink(try #require(URL(string: text))) == nil)
    }
}
