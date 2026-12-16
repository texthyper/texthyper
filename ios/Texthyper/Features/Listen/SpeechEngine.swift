import Foundation

/// Speaks an article's paragraphs, one after the other, for ArticleSpeaker.
@MainActor
protocol SpeechEngine: AnyObject {
    /// A paragraph has been spoken to its end.
    var onParagraphSpoken: ((Int) -> Void)? { get set }

    /// Speaks from a paragraph on, in place of whatever was being spoken.
    func speak(_ paragraphs: [String], from index: Int)
    func pause()
    func resume()
    func stop()
    func setRate(_ rate: Double)
}
