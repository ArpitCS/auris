import SwiftUI

/// Edits the spoken-replacement dictionary used when generating audio.
struct PronunciationEditor: View {
    private struct Entry: Identifiable {
        let id = UUID()
        var word: String
        var spoken: String
    }

    @State private var entries: [Entry] = []
    @State private var newWord = ""
    @State private var newSpoken = ""

    private var canAdd: Bool {
        !newWord.trimmingCharacters(in: .whitespaces).isEmpty && !newSpoken.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        SettingsSection("Add a pronunciation", footer: "Matches whole words, ignoring case. Applies to chapters generated from now on.") {
            HStack(spacing: AurisSpacing.sm) {
                TextField("Word as written", text: $newWord)
                    .textFieldStyle(.roundedBorder)
                Image(systemName: "arrow.right").foregroundStyle(AurisColors.textSecondary)
                TextField("Say it like\u{2026}  e.g. Her my oh nee", text: $newSpoken)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                SettingsButton("Add", prominent: true, action: add)
                    .opacity(canAdd ? 1 : 0.4)
                    .disabled(!canAdd)
            }
            .padding(AurisSpacing.lg)
        }

        SettingsSection("Your dictionary") {
            if entries.isEmpty {
                Text("No custom pronunciations yet.")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textSecondary)
                    .padding(AurisSpacing.lg)
            } else {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { SettingsDivider() }
                    HStack(spacing: AurisSpacing.md) {
                        Text(entry.word)
                            .font(AurisFonts.bodyBold)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "arrow.right").foregroundStyle(AurisColors.textSecondary)
                        Text(entry.spoken)
                            .font(AurisFonts.body)
                            .foregroundStyle(AurisColors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            entries.removeAll { $0.id == entry.id }
                            save()
                        } label: { Image(systemName: "trash").foregroundStyle(AurisColors.textSecondary) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(entry.word)")
                    }
                    .padding(.horizontal, AurisSpacing.lg)
                    .padding(.vertical, AurisSpacing.sm + 2)
                }
            }
        }
        .onAppear {
            entries = PronunciationStore.load()
                .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
                .map { Entry(word: $0.key, spoken: $0.value) }
        }
    }

    private func add() {
        guard canAdd else { return }
        entries.removeAll { $0.word.caseInsensitiveCompare(newWord) == .orderedSame }
        entries.append(Entry(word: newWord.trimmingCharacters(in: .whitespaces), spoken: newSpoken))
        entries.sort { $0.word.localizedCaseInsensitiveCompare($1.word) == .orderedAscending }
        newWord = ""; newSpoken = ""
        save()
    }

    private func save() {
        PronunciationStore.save(Dictionary(entries.map { ($0.word, $0.spoken) }, uniquingKeysWith: { $1 }))
    }
}
