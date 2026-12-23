import Foundation
import NesosKit
import Testing

struct LinkTests {
    @Test(arguments: ["nesos://widget/world-clocks", "nesos://widget/world-clocks/"])
    func namesAWidget(_ link: String) throws {
        #expect(NesosLink(try #require(URL(string: link))) == .widget("world-clocks"))
    }

    @Test(arguments: [
        "nesos://widget/", "nesos://widget/../x", "nesos://widget/a/b", "nesos://widget/a.sh", "nesos://widget/a%2Fb", "nesos://widget/A",
        "nesos://widget/a?install=1", "nesos://widget/a#b", "nesos://me@widget/a", "nesos://install/a", "https://widget/a", "nesos:widget/a",
        "nesos://widget/\(String(repeating: "a", count: 42))",
    ])
    func refusesTheRest(_ link: String) throws {
        #expect(NesosLink(try #require(URL(string: link))) == nil)
    }
}
