import SwiftData
import SwiftUI
import TexthyperKit

/// Instapaper's "Saved" sheet: a big confirmation, then Tag, Move and Archive
/// along the bottom. Dismisses itself after the configured delay.
struct SavedSheetView: View {
    @Bindable var model: SaveModel
    @State private var picker: Picker?

    private enum Picker: Identifiable {
        case tags, folders
        var id: Self { self }
    }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color(.tertiaryLabel))
                .frame(width: 40, height: 5)
                .padding(.top, 8)
            Spacer()
            status
            Spacer()
            if case .saved = model.state {
                actions
                    .padding(.bottom, 40)
            } else if case .notSignedIn = model.state {
                Button("Done", action: model.done)
                    .buttonStyle(.borderedProminent)
                    .padding(.bottom, 40)
            } else if case .failed = model.state {
                Button("Close", action: model.done)
                    .buttonStyle(.bordered)
                    .padding(.bottom, 40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.height > 60 { model.done() }
            }
        )
        .sheet(item: $picker, onDismiss: model.userIsInteracting) { picker in
            switch picker {
            case .tags:
                ShareTagPicker(model: model)
            case .folders:
                ShareFolderPicker(model: model)
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        VStack(spacing: 16) {
            switch model.state {
            case .saving:
                ProgressView().controlSize(.large)
                Text("Saving…").font(.title3)
            case let .saved(_, queued):
                Image(systemName: queued ? "tray.and.arrow.down.fill" : "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(queued ? .secondary : .primary)
                    .symbolEffect(.bounce, value: model.state)
                Text(queued ? "Saved for later" : "Saved")
                    .font(.title3.weight(.medium))
                if queued {
                    Text("It uploads the next time Texthyper syncs.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                if let title = model.title {
                    Text(title)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                // Offline there is no text to read yet.
                if !queued {
                    Button(action: model.read) {
                        Text("Read Now")
                            .font(.headline)
                            .foregroundStyle(Color(.systemBackground))
                            .padding(.horizontal, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(.primary)
                    .padding(.top, 8)
                }
            case .notSignedIn:
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                Text("Sign in to Texthyper first")
                    .font(.title3.weight(.medium))
                Text("Open the app and sign in, then share again.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            case let .failed(message):
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 56))
                    .foregroundStyle(.orange)
                Text("Couldn't save")
                    .font(.title3.weight(.medium))
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 44) {
            action("Tag", systemImage: model.tags.isEmpty ? "tag" : "tag.fill") {
                model.userIsInteracting()
                picker = .tags
            }
            action("Move", systemImage: model.folderID == nil ? "folder" : "folder.fill") {
                model.userIsInteracting()
                picker = .folders
            }
            action(model.archived ? "Archived" : "Archive", systemImage: model.archived ? "archivebox.fill" : "archivebox") {
                model.userIsInteracting()
                Task {
                    await model.apply(ArticlePatch(archived: !model.archived))
                }
            }
        }
    }

    private func action(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 20))
                    .frame(width: 56, height: 56)
                    .background(Color(.secondarySystemBackground), in: Circle())
                Text(title)
                    .font(.caption)
            }
        }
        .buttonStyle(.plain)
    }
}

struct ShareFolderPicker: View {
    @Bindable var model: SaveModel
    @Environment(\.dismiss) private var dismiss
    @State private var folders: [Folder] = []

    var body: some View {
        NavigationStack {
            List {
                row(id: nil, name: "Home", systemImage: "house")
                ForEach(folders) { folder in
                    row(id: folder.id, name: folder.name, systemImage: "folder")
                }
            }
            .navigationTitle("Move to Folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                let context = ModelContext((try? Store.sharedContainer()) ?? (try! Store.inMemoryContainer()))
                folders = (try? context.fetch(FetchDescriptor<Folder>(sortBy: [SortDescriptor(\.position), SortDescriptor(\.name)]))) ?? []
            }
        }
    }

    private func row(id: String?, name: String, systemImage: String) -> some View {
        Button {
            Task { await model.apply(ArticlePatch(folderID: .some(id))) }
            dismiss()
        } label: {
            HStack {
                Label(name, systemImage: systemImage)
                Spacer()
                if id == model.folderID {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
        }
        .foregroundStyle(.primary)
    }
}

struct ShareTagPicker: View {
    @Bindable var model: SaveModel
    @Environment(\.dismiss) private var dismiss
    @State private var known: [String] = []
    @State private var selected: Set<String> = []
    @State private var newTag = ""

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
                    ForEach(Array(Set(known).union(selected)).sorted(), id: \.self) { name in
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
                        Task { await model.apply(ArticlePatch(tags: selected.sorted())) }
                        dismiss()
                    }
                }
            }
            .task {
                selected = Set(model.tags)
                let context = ModelContext((try? Store.sharedContainer()) ?? (try! Store.inMemoryContainer()))
                known = ((try? context.fetch(FetchDescriptor<Tag>(sortBy: [SortDescriptor(\.name)]))) ?? []).map(\.name)
            }
        }
    }

    private func addTag() {
        let name = newTag.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        selected.insert(name)
        newTag = ""
    }
}
