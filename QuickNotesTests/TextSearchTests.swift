import Foundation
import Testing
@testable import QuickNotes

struct TextSearchTests {
    private let text = "Cat cat CAT concat"

    @Test func ignoringCaseFindsEveryMatch() {
        #expect(TextSearch.matches(of: "cat", in: text, matchCase: false).map(\.location) == [0, 4, 8, 15])
    }

    @Test func matchingCaseFindsOnlyExactMatches() {
        #expect(TextSearch.matches(of: "cat", in: text, matchCase: true).map(\.location) == [4, 15])
    }

    @Test func emptyQueryMatchesNothing() {
        #expect(TextSearch.matches(of: "", in: text, matchCase: false).isEmpty)
    }

    @Test func specialCharactersAreLiteral() {
        #expect(TextSearch.matches(of: "a.b", in: "axb a.b", matchCase: false).map(\.location) == [4])
    }

    @Test func nextMatchStartsAtTheCaretAndWrapsAround() {
        let m = TextSearch.matches(of: "cat", in: text, matchCase: false)
        #expect(TextSearch.index(of: m, from: 0) == 0)
        #expect(TextSearch.index(of: m, from: 5) == 2)
        #expect(TextSearch.index(of: m, from: 17) == 0)
        #expect(TextSearch.index(of: [], from: 0) == nil)
    }

    @Test func replaceAllRespectsCase() {
        #expect(TextSearch.replacingAll("cat", with: "dog", in: text, matchCase: true) == ("Cat dog CAT condog", 2))
        #expect(TextSearch.replacingAll("cat", with: "dog", in: text, matchCase: false) == ("dog dog dog condog", 4))
    }

    @Test func replacementMayContainTheQuery() {
        #expect(TextSearch.replacingAll("a", with: "aa", in: "a a", matchCase: true) == ("aa aa", 2))
    }
}
