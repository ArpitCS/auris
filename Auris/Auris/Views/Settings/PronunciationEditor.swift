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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tell the narrator how to say names and unusual words. Applies to chapters generated from now on.")
                .font(.callout).foregroundStyle(.secondary)

            HStack {
                TextField("Word as written", text: $newWord)
                TextField("Say it like (e.g. Her my oh nee)", text: $newSpoken)
                Button("Add") {
                    entries.append(Entry(word: newWord, spoken: newSpoken))
                    newWord = ""; newSpoken = ""
                    save()
                }
                .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty || newSpoken.isEmpty)
            }

            List {
                ForEach(entries) { entry in
                    HStack {
                        Text(entry.word).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        Text(entry.spoken).frame(maxWidth: .infinity, alignment: .leading)
                        Button(role: .destructive) {
                            entries.removeAll { $0.id == entry.id }
                            save()
                        } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .padding()
        .onAppear {
            entries = PronunciationStore.load()
                .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
                .map { Entry(word: $0.key, spoken: $0.value) }
        }
    }

    private func save() {
        PronunciationStore.save(Dictionary(entries.map { ($0.word, $0.spoken) }, uniquingKeysWith: { $1 }))
    }
}
