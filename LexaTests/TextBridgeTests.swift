import Foundation
import Testing
@testable import Lexa

struct TextBridgeSliceTests {
    /// The range comes from another app through Accessibility. `location + length` trapped on
    /// overflow and stopped Lexa. (BugFixPropertyTests covers small ranges.)
    @Test func hostileRangesDoNotTrap() {
        #expect(TextBridge.sliceUTF16("hello", location: Int.max, length: 1) == nil)
        #expect(TextBridge.sliceUTF16("hello", location: 1, length: Int.max) == nil)
        #expect(TextBridge.sliceUTF16("hello", location: -1, length: 2) == nil)
        #expect(TextBridge.sliceUTF16("hello", location: 5, length: 1) == nil)
        #expect(TextBridge.sliceUTF16("hello", location: 0, length: 0) == nil)
    }
}
