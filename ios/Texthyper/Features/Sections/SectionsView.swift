import SwiftData
import SwiftUI
import TexthyperKit

struct SectionsView: View {
    @Binding var selection: LibrarySection?

    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Folder.position), SortDescriptor(\Folder.name)]) private var folders: [Folder]
    @Query(sort: \Tag.name) private var tags: [Tag]
    @AppStorage("showSectionCounts") private var showCounts = true

    @State private var counts: LibraryCounts?
    @State private var showingSettings = false
    @State private var showingAddLink = false
    @State private var showingNewFolder = false
    @State private var newFolderName = ""

    var body: some View {
        List(selection: $selection) {
            Section {
                row(.home)
                row(.liked)
                row(.archive)
                row(.notes)
            }
            Section("Folders") {
                ForEach(folders) { folder in
                    row(.folder(id: folder.id), title: folder.name)
                }
                Button {
                    showingNewFolder = true
                } label: {
                    Label("New Folder", systemImage: "plus")
                }
            }
            if !tags.isEmpty {
                Section("Tags") {
                    ForEach(tags) { tag in
                        row(.tag(name: tag.name), title: tag.name)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .task(id: showCounts ? model.storeRevision : -1) {
            guard showCounts else { return }
            if counts != nil {
                // A burst of saves (a sync page, a swipe through the list) counts once.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
            }
            counts = await LibraryCounts.count(in: model.container)
        }
        .navigationTitle("Texthyper")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showingSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAddLink = true
                } label: {
                    Label("Add Link", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showingAddLink) {
            AddLinkView()
        }
        .alert("New Folder", isPresented: $showingNewFolder) {
            TextField("Name", text: $newFolderName)
            Button("Cancel", role: .cancel) { newFolderName = "" }
            Button("Create") {
                let name = newFolderName.trimmingCharacters(in: .whitespaces)
                newFolderName = ""
                guard !name.isEmpty else { return }
                Task { await model.createFolder(named: name) }
            }
        }
    }

    private func row(_ section: LibrarySection, title: String? = nil) -> some View {
        HStack {
            Label(title ?? section.title(in: context), systemImage: section.systemImage)
            Spacer()
            if showCounts, let counts {
                Text(counts[section], format: .number)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .tag(section)
    }
}
