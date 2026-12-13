import SwiftUI
import TexthyperKit

/// The toolbar that floats by a highlight that was tapped. Colours on top,
/// actions with icons below.
struct HighlightToolbar: View {
    let quote: String
    let color: String
    let comment: String?
    /// The passage as an image, and the text and link that go with it.
    let shareCard: HighlightCard
    let articleURL: String
    /// The passage on screen, in the web view's coordinates.
    let anchor: CGRect
    /// The bars the card should stay clear of.
    let insets: EdgeInsets
    let onColor: (String) -> Void
    let onNote: () -> Void
    let onLookUp: () -> Void
    let onDelete: () -> Void

    @State private var copied = false

    private var isLookUpWorthy: Bool {
        quote.split(separator: " ").count <= 3
    }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width - 32, 340)
            let top = insets.top + 8
            let bottom = geometry.size.height - insets.bottom - 8
            // Room for the card (and the selection handles) on that side.
            let height: CGFloat = comment == nil ? 125 : 215
            let fitsAbove = anchor.minY - 24 - height > top
            let fitsBelow = anchor.maxY + 26 + height < bottom
            let above = fitsAbove || !fitsBelow
            let y = fitsAbove ? anchor.minY - 24 : fitsBelow ? anchor.maxY + 26 : bottom
            let x = min(max(anchor.midX - width / 2, 16), geometry.size.width - width - 16)

            card
                .frame(width: width)
                .frame(height: 0, alignment: above ? .bottom : .top)
                .offset(x: x, y: y)
                // It fades in where it belongs; animating the layout too made
                // it slide in from the corner it is first measured at.
                .transaction { $0.animation = nil }
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }

    private var card: some View {
        VStack(spacing: 0) {
            if let comment, !comment.isEmpty {
                Button(action: onNote) {
                    Text(comment)
                        .font(.callout)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 4)
                }
                .foregroundStyle(.primary)
            }
            HStack(spacing: 0) {
                ForEach(HighlightColor.all, id: \.self) { name in
                    Button {
                        onColor(name)
                    } label: {
                        Circle()
                            .fill(HighlightColor(name).swatch)
                            .frame(width: 26, height: 26)
                            .overlay {
                                if name == color {
                                    Circle().strokeBorder(.primary, lineWidth: 2).padding(-4)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel(name.capitalized)
                    .accessibilityAddTraits(name == color ? .isSelected : [])
                }
                Divider().frame(height: 24).padding(.horizontal, 4)
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.body)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Delete Highlight")
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)

            Divider().padding(.horizontal, 14)

            HStack(spacing: 0) {
                action(comment == nil ? "Note" : "Edit Note", systemImage: "square.and.pencil", perform: onNote)
                action(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = quote
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                }
                if isLookUpWorthy {
                    action("Look Up", systemImage: "character.book.closed", perform: onLookUp)
                }
                shareLink
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .background(.thickMaterial, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.16), radius: 18, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("highlight-toolbar")
    }

    /// The card is drawn only once the share sheet asks for it.
    private var shareLink: some View {
        let image = HighlightCard.PNG(card: shareCard)
        return ShareLink(item: image, subject: Text(shareCard.title), message: Text(shareCard.message(url: articleURL)), preview: SharePreview(shareCard.title, image: image)) {
            actionLabel("Share", systemImage: "square.and.arrow.up")
        }
    }

    private func action(_ title: String, systemImage: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            actionLabel(title, systemImage: systemImage)
        }
    }

    private func actionLabel(_ title: String, systemImage: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 19))
                .frame(height: 24)
                .contentTransition(.symbolEffect(.replace))
            Text(title)
                .font(.caption2)
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The system dictionary for a word or two.
struct LookUpView: UIViewControllerRepresentable {
    let term: String

    func makeUIViewController(context _: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }

    func updateUIViewController(_: UIReferenceLibraryViewController, context _: Context) {}
}

struct HighlightsPanel: View {
    let highlights: [Highlight]
    let results: [String: ReaderController.PaintResult]
    let onSelect: (Highlight) -> Void
    let onEdit: (Highlight) -> Void
    let onDelete: (Highlight) -> Void

    var body: some View {
        List {
            if highlights.isEmpty {
                ContentUnavailableView("No highlights", systemImage: "highlighter", description: Text("Select text in the article to highlight it."))
                    .listRowSeparator(.hidden)
            }
            ForEach(highlights) { highlight in
                Button {
                    onSelect(highlight)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HighlightSummaryRow(highlight: highlight)
                        if results[highlight.id]?.orphaned == true {
                            Label("Not found in the current text", systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .padding(.leading, 10)
                        }
                    }
                }
                .foregroundStyle(.primary)
                .disabled(results[highlight.id]?.orphaned == true)
                .swipeActions {
                    Button(role: .destructive) {
                        onDelete(highlight)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button {
                        onEdit(highlight)
                    } label: {
                        Label("Note", systemImage: "text.bubble")
                    }
                    .tint(.inkFill)
                }
                .contextMenu {
                    Button {
                        onEdit(highlight)
                    } label: {
                        Label(highlight.comment == nil ? "Add Note" : "Edit Note", systemImage: "text.bubble")
                    }
                    Button {
                        UIPasteboard.general.string = highlight.quoteExact
                    } label: {
                        Label("Copy Text", systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive) {
                        onDelete(highlight)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("^[\(highlights.count) Highlight](inflect: true)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !highlights.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: exportText) {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
    }

    private var exportText: String {
        highlights.map { highlight in
            var s = "> \(highlight.quoteExact)"
            if let comment = highlight.comment, !comment.isEmpty { s += "\n\n\(comment)" }
            return s
        }
        .joined(separator: "\n\n---\n\n")
    }
}

struct NoteEditorView: View {
    let highlight: Highlight
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(highlight.quoteExact)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1.5).fill(HighlightColor(highlight.color).swatch).frame(width: 3)
                    }
                TextEditor(text: $text)
                    .focused($focused)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Add a note…")
                                .foregroundStyle(.tertiary)
                                .padding(.top, 16)
                                .padding(.leading, 13)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .padding()
            .navigationTitle(highlight.comment == nil ? "Add Note" : "Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.setComment(highlight, text)
                        dismiss()
                    }
                }
            }
            .onAppear {
                text = highlight.comment ?? ""
                focused = true
            }
        }
    }
}

/// The Highlights button's icon with the number of highlights on it. The
/// system's badge is always red.
enum HighlightsIcon {
    /// Drawn once: the reader's body runs again with every progress save.
    @MainActor private static var cache: [String: UIImage] = [:]

    @MainActor
    static func image(count: Int, dark: Bool) -> UIImage {
        let key = "\(count) \(dark)"
        if let image = cache[key] { return image }
        let image = draw(count: count, dark: dark)
        cache[key] = image
        return image
    }

    private static func draw(count: Int, dark: Bool) -> UIImage {
        // A fixed size: the bar caps its own symbols but not an image.
        let configuration = UIImage.SymbolConfiguration(pointSize: 17, weight: .regular, scale: .large)
        let symbol = UIImage(systemName: "highlighter", withConfiguration: configuration)!
        guard count > 0 else { return symbol }

        let text = count.formatted() as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: UIColor(Color.onYellow),
        ]
        let textSize = text.size(withAttributes: attributes)
        let badge = CGSize(width: max(16, textSize.width + 8), height: 16)
        // Room for the badge on both sides keeps the pen in the middle.
        let size = CGSize(width: symbol.size.width + badge.width, height: symbol.size.height + 14)
        return UIGraphicsImageRenderer(size: size).image { _ in
            symbol.withTintColor(dark ? UIColor(white: 0.96, alpha: 1) : UIColor(white: 0.07, alpha: 1), renderingMode: .alwaysOriginal)
                .draw(at: CGPoint(x: badge.width / 2, y: 7))
            let frame = CGRect(x: size.width - badge.width, y: 0, width: badge.width, height: badge.height)
            UIColor(Color.brandYellow).setFill()
            UIBezierPath(roundedRect: frame, cornerRadius: 8).fill()
            text.draw(at: CGPoint(x: frame.midX - textSize.width / 2, y: frame.midY - textSize.height / 2), withAttributes: attributes)
        }.withRenderingMode(.alwaysOriginal)
    }
}
