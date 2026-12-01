import Testing
@testable import HarfselKit

@Test func versionIsSet() {
    #expect(!HarfselKit.version.isEmpty)
}
