import CoreTransferable
import SwiftUI
import TexthyperKit

/// A highlight as a square share image, drawn on the device so it works
/// offline and for highlights that haven't uploaded yet. Follows the web's
/// card (app/models/highlight/card.rb): the passage in Literata on a paper
/// tint of the highlight's colour, the note under it, the article below.
struct HighlightCard: View, Sendable {
    let quote: String
    let color: String
    let comment: String?
    let title: String
    let byline: String

    /// 1080 pixels square at the renderer's scale.
    static let side: CGFloat = 360
    static let scale: CGFloat = 3

    var body: some View {
        let tint = Self.tints[color] ?? Self.tints["yellow"]!
        VStack(alignment: .leading, spacing: 0) {
            RoundedRectangle(cornerRadius: 1)
                .fill(tint.bar)
                .frame(width: 24, height: 2.7)
                .padding(.bottom, 16)
            // The largest size that fits, as on the web.
            ViewThatFits(in: .vertical) {
                ForEach(Self.quoteSizes, id: \.self) { size in
                    passage(size: size)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
            .padding(.bottom, 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Self.text)
                    .lineLimit(2)
                HStack(alignment: .lastTextBaseline) {
                    Text(byline)
                        .font(.system(size: 8.7))
                        .foregroundStyle(Self.muted)
                        .lineLimit(1)
                    Spacer(minLength: 16)
                    Text("Texthyper")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(Self.muted)
                }
            }
        }
        .padding(30)
        .frame(width: Self.side, height: Self.side, alignment: .topLeading)
        .background(tint.background)
        .environment(\.colorScheme, .light)
    }

    private static let quoteSizes: [CGFloat] = Array(stride(from: 20, through: 8.67, by: -0.67))

    private func passage(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\u{201C}\(quote)\u{201D}")
                .font(.custom("Literata", fixedSize: size))
                .lineSpacing(size * 0.28)
                .foregroundStyle(Self.text)
            if let comment, !comment.isEmpty {
                Text(comment)
                    .font(.system(size: max(size / 2, 8)))
                    .lineSpacing(2.5)
                    .foregroundStyle(Self.soft)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @MainActor
    func image() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = Self.scale
        return renderer.uiImage
    }

    private struct Tint {
        let background: Color
        let bar: Color
    }

    private static let tints: [String: Tint] = [
        "yellow": Tint(background: Color(uiColor: UIColor(rgb: 0xF6ECC9)), bar: Color(uiColor: UIColor(rgb: 0xD9A92F))),
        "green": Tint(background: Color(uiColor: UIColor(rgb: 0xE3EFDC)), bar: Color(uiColor: UIColor(rgb: 0x5F9F5A))),
        "blue": Tint(background: Color(uiColor: UIColor(rgb: 0xE0EAF7)), bar: Color(uiColor: UIColor(rgb: 0x5A86C9))),
        "pink": Tint(background: Color(uiColor: UIColor(rgb: 0xF7E2EA)), bar: Color(uiColor: UIColor(rgb: 0xCF5F8E))),
        "purple": Tint(background: Color(uiColor: UIColor(rgb: 0xEBE3F7)), bar: Color(uiColor: UIColor(rgb: 0x8A63C9))),
    ]
    private static let text = Color(uiColor: UIColor(rgb: 0x1F1D1A))
    private static let soft = Color(uiColor: UIColor(rgb: 0x4B4640))
    private static let muted = Color(uiColor: UIColor(rgb: 0x7A736A))
}

extension HighlightCard {
    init(_ highlight: Highlight, article: Article) {
        self.init(
            quote: highlight.quoteExact,
            color: highlight.color,
            comment: highlight.comment,
            title: article.title,
            byline: [article.author, article.domain].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: "  ·  ")
        )
    }

    /// The card as a PNG for sharing, rendered when it is exported.
    struct PNG: Transferable {
        let card: HighlightCard

        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .png) { item in
                guard let data = await item.card.image()?.pngData() else { throw CocoaError(.fileWriteUnknown) }
                return data
            }
            .suggestedFileName("Highlight.png")
        }
    }

    /// What goes with the image: the passage, where it's from, and the link.
    func message(url: String) -> String {
        "\u{201C}\(quote)\u{201D}\n\n\(title)\n\(url)"
    }
}
