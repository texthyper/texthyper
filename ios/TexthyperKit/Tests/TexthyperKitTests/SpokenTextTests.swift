import Testing
@testable import TexthyperKit

struct SpokenTextTests {
    @Test func leavesOutWordsInOtherScripts() {
        #expect(SpokenText.latinOnly("leisure, scholē (σχολή), is where") == "leisure, scholē, is where")
        #expect(SpokenText.latinOnly("Tokyo (東京, とうきょう) is large") == "Tokyo is large")
        #expect(SpokenText.latinOnly("The word мир means peace.") == "The word means peace.")
    }

    @Test func keepsAccentsSymbolsAndBrackets() {
        for text in ["Café Köhler (naïve) cost €5.", "The area is π times r².", "It works [1] (really).", "We use .NET, a .5 chance."] {
            #expect(SpokenText.latinOnly(text) == text)
        }
    }

    @Test func groupsShortSentencesAndSplitsLongParagraphs() {
        #expect(SpokenText.passages(in: "So what? It works. I tried it.") == ["So what? It works. I tried it."])
        #expect(SpokenText.passages(in: "So what? It works. I tried it.", soon: true) == ["So what?", "It works.", "I tried it."])
        let sentence = "This sentence is here to fill up the paragraph with about eighty characters of it."
        let passages = SpokenText.passages(in: Array(repeating: sentence, count: 6).joined(separator: " "))
        #expect(passages.count == 3)
        #expect(passages.joined(separator: " ") == Array(repeating: sentence, count: 6).joined(separator: " "))
    }

    @Test func cutsAVeryLongSentenceWithoutLosingWords() {
        let clause = "the road went on past the houses and the fields"
        let sentence = Array(repeating: clause, count: 12).joined(separator: ", ") + "."
        let passages = SpokenText.passages(in: sentence)
        #expect(passages.count > 1)
        #expect(passages.allSatisfy { $0.count <= 350 })
        #expect(passages.joined(separator: " ") == sentence)
    }

    @Test func skipsParagraphsWithNothingToSay() {
        #expect(SpokenText.passages(in: "* * *").isEmpty)
        #expect(SpokenText.passages(in: "σχολή").isEmpty)
    }
}
