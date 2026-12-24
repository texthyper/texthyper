import SwiftData
import SwiftUI
import TexthyperKit

enum ArticleSheet: Identifiable {
    case move([Article])
    case tags([Article])
    case rename(Article)
    case report(Article)

    var id: String {
        switch self {
        case let .move(articles): "move-" + articles.map(\.id).joined(separator: ",")
        case let .tags(articles): "tags-" + articles.map(\.id).joined(separator: ",")
        case let .rename(article): "rename-\(article.id)"
        case let .report(article): "report-\(article.id)"
        }
    }
}

struct ArticleSheetView: View {
    let sheet: ArticleSheet

    var body: some View {
        switch sheet {
        case let .move(articles):
            FolderPickerView(articles: articles)
        case let .tags(articles):
            TagEditorView(articles: articles)
        case let .rename(article):
            RenameArticleView(article: article)
        case let .report(article):
            ReportArticleView(article: article)
        }
    }
}

struct FolderPickerView: View {
    let articles: [Article]
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\Folder.position), SortDescriptor(\Folder.name)]) private var folders: [Folder]
    @State private var newFolderName = ""
    @State private var creating = false

    private var currentFolderID: String? {
        let ids = Set(articles.map(\.folderID))
        return ids.count == 1 ? ids.first ?? nil : nil
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    folderRow(id: nil, name: "Home", systemImage: "house")
                    ForEach(folders) { folder in
                        folderRow(id: folder.id, name: folder.name, systemImage: "folder")
                    }
                }
                Section {
                    HStack {
                        TextField("New folder", text: $newFolderName)
                            .submitLabel(.done)
                            .onSubmit(createFolder)
                        Button("Create", action: createFolder)
                            .disabled(newFolderName.trimmingCharacters(in: .whitespaces).isEmpty || creating)
                    }
                }
            }
            .navigationTitle("Move to Folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func folderRow(id: String?, name: String, systemImage: String) -> some View {
        Button {
            model.patch(articles, ArticlePatch(folderID: .some(id)))
            dismiss()
        } label: {
            HStack {
                Label(name, systemImage: systemImage)
                Spacer()
                if id == currentFolderID {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
        }
        .foregroundStyle(.primary)
    }

    private func createFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        creating = true
        Task {
            await model.createFolder(named: name)
            newFolderName = ""
            creating = false
        }
    }
}

struct TagEditorView: View {
    let articles: [Article]
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Tag.name) private var allTags: [Tag]
    @State private var selected: Set<String> = []
    @State private var newTag = ""
    @State private var shared: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Add a tag", text: $newTag)
                            .textInputAutocapitalization(.never)
                            .submitLabel(.done)
                            .onSubmit(addTag)
                        Button("Add", action: addTag)
                            .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section {
                    ForEach(tagNames, id: \.self) { name in
                        Button {
                            if selected.contains(name) { selected.remove(name) } else { selected.insert(name) }
                        } label: {
                            HStack {
                                Label(name, systemImage: "tag")
                                Spacer()
                                if selected.contains(name) {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("Tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        addTag()
                        // Only what was ticked or unticked changes, so each
                        // article keeps the tags the others don't have.
                        let added = selected.subtracting(shared)
                        let removed = shared.subtracting(selected)
                        for article in articles {
                            model.setTags(article, Set(article.tags).subtracting(removed).union(added).sorted())
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                // Tags every selected article already has.
                shared = articles.map { Set($0.tags) }.reduce(nil) { acc, tags in acc.map { $0.intersection(tags) } ?? tags } ?? []
                selected = shared
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var tagNames: [String] {
        Array(Set(allTags.map(\.name)).union(selected)).sorted()
    }

    private func addTag() {
        let name = newTag.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        selected.insert(name)
        newTag = ""
    }
}

struct RenameArticleView: View {
    let article: Article
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title, axis: .vertical)
                    .lineLimit(1 ... 4)
                Text(article.url)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .navigationTitle("Edit Title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.rename(article, to: title)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { title = article.title }
        }
        .presentationDetents([.medium])
    }
}

/// Tells the server an article came out wrong. Unlike the other sheets it
/// needs a connection: reports aren't queued for the next sync.
struct ReportArticleView: View {
    let article: Article
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var problem: ArticleReportInput.Problem?
    @State private var comment = ""
    @State private var sending = false
    @State private var sent = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if sent {
                    ContentUnavailableView("Thanks for the Report", systemImage: "checkmark.circle", description: Text("We'll look at this article and fix how Texthyper reads its site."))
                } else {
                    form
                }
            }
            .navigationTitle("Report a Problem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if sent {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if sending {
                            ProgressView()
                        } else {
                            Button("Send", action: send).disabled(!canSend)
                        }
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private var form: some View {
        Form {
            Section {
                ForEach(ArticleReportInput.Problem.allCases) { option in
                    Button {
                        problem = option
                    } label: {
                        HStack {
                            Text(option.title)
                            Spacer()
                            if option == problem {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                }
            } header: {
                Text("What's wrong?")
            }
            Section {
                TextField(problem == .other ? "Tell us what's wrong" : "Which part looks off, and how (optional)", text: $comment, axis: .vertical)
                    .lineLimit(3 ... 8)
            } header: {
                Text("Details")
            } footer: {
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
    }

    private var trimmedComment: String {
        comment.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        guard let problem else { return false }
        return problem != .other || !trimmedComment.isEmpty
    }

    private func send() {
        guard let problem else { return }
        let input = ArticleReportInput(
            problem: problem,
            comment: trimmedComment.isEmpty ? nil : trimmedComment,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        )
        sending = true
        error = nil
        Task {
            do {
                try await model.client.reportArticle(id: article.id, input)
                sent = true
            } catch {
                self.error = error.localizedDescription
            }
            sending = false
        }
    }
}

extension ArticleReportInput.Problem {
    var title: String {
        switch self {
        case .formatting: "Formatting looks wrong"
        case .images: "Images are missing or broken"
        case .missingText: "Text is missing or cut off"
        case .wrongPage: "Not the article (paywall, login or cookie notice)"
        case .other: "Something else"
        }
    }
}

struct AddLinkView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("https://", text: $text)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(save)
                PasteButton(payloadType: String.self) { strings in
                    guard let string = strings.first else { return }
                    text = string.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            .navigationTitle("Add Link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(url == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var url: URL? {
        var candidate = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !candidate.isEmpty, !candidate.contains("://") {
            candidate = "https://" + candidate
        }
        guard let url = URL(string: candidate), url.host() != nil else { return nil }
        return url
    }

    private func save() {
        guard let url else { return }
        model.saveURL(url)
        dismiss()
    }
}
