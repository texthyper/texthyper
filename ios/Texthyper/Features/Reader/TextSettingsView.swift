import SwiftUI

/// The "Aa" sheet: theme, font, size, line spacing, width, justification.
struct TextSettingsView: View {
    @Bindable var settings: ReaderSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        ForEach([ReaderSettings.Theme.light, .sepia, .dark, .black]) { theme in
                            Button {
                                settings.theme = theme
                            } label: {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(theme.background)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(settings.theme == theme ? Color.accentColor : Color(.separator), lineWidth: settings.theme == theme ? 2 : 1)
                                    }
                                    .overlay {
                                        Text("Aa").font(.system(.body, design: .serif)).foregroundStyle(theme.foreground)
                                    }
                                    .frame(height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(theme.title)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                    Toggle("Match System Appearance", isOn: Binding(
                        get: { settings.theme == .system },
                        set: { settings.theme = $0 ? .system : .light }
                    ))
                    .tint(.inkFill)
                }

                Section {
                    Picker("Font", selection: $settings.fontID) {
                        Section("Serif") {
                            ForEach(ReaderSettings.Font.all.filter(\.serif)) { font in
                                Text(font.title).tag(font.id)
                            }
                        }
                        Section("Sans-serif") {
                            ForEach(ReaderSettings.Font.all.filter { !$0.serif }) { font in
                                Text(font.title).tag(font.id)
                            }
                        }
                    }
                    .pickerStyle(.navigationLink)
                    stepper("Font Size", value: $settings.fontSize, range: ReaderSettings.fontSizeRange, smaller: "textformat.size.smaller", larger: "textformat.size.larger")
                    stepper("Line Spacing", value: $settings.lineHeight, range: ReaderSettings.lineHeightRange, smaller: "arrow.down.right.and.arrow.up.left", larger: "arrow.up.left.and.arrow.down.right")
                    Picker("Width", selection: $settings.width) {
                        Text("Narrow").tag(ReaderSettings.Width.narrow)
                        Text("Normal").tag(ReaderSettings.Width.normal)
                        Text("Wide").tag(ReaderSettings.Width.wide)
                        Text("Full").tag(ReaderSettings.Width.full)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Justify Text", isOn: $settings.justify)
                        .tint(.inkFill)
                }

                if settings.twoPagesAvailable {
                    Section {
                        Toggle("Two Pages", isOn: $settings.twoPages)
                            .tint(.inkFill)
                        if settings.twoPages {
                            Toggle("Page Turn Animation", isOn: $settings.pageTurns)
                                .tint(.inkFill)
                        }
                    } footer: {
                        Text("Shows the article as two pages side by side, like an open book. Swipe, or tap the edge of a page, to turn it. Tap the middle for the toolbar.")
                    }
                }
            }
            .navigationTitle("Text Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The sheet needs a way out; the popover closes on a tap outside.
                if sizeClass == .compact {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
    }

    private func stepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, smaller: String, larger: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button {
                value.wrappedValue = max(range.lowerBound, value.wrappedValue - 1)
            } label: {
                Image(systemName: smaller)
            }
            .disabled(value.wrappedValue <= range.lowerBound)
            .buttonStyle(.bordered)
            Button {
                value.wrappedValue = min(range.upperBound, value.wrappedValue + 1)
            } label: {
                Image(systemName: larger)
            }
            .disabled(value.wrappedValue >= range.upperBound)
            .buttonStyle(.bordered)
        }
    }
}
