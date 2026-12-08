import SwiftUI

/// The C# collections cheat sheet to skim before a Grind problem (`Content/cheatsheet.json`):
/// one section per container, each with when to use it and well-commented, spaced-out code.
struct CheatSheetSection: Codable, Identifiable, Hashable {
    let title: String
    let when: String
    let code: String
    var id: String { title }

    static let all: [CheatSheetSection] = {
        guard let url = Bundle.main.url(forResource: "cheatsheet", withExtension: "json", subdirectory: "Content"),
              let data = try? Data(contentsOf: url),
              let sections = try? JSONDecoder().decode([CheatSheetSection].self, from: data) else { return [] }
        return sections
    }()
}

struct CheatSheetView: View {
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    jumpBar(proxy)
                    ForEach(CheatSheetSection.all) { s in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(s.title).font(.title2.weight(.bold))
                            Text(s.when).font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            CodeBlock(code: s.code, copyable: true)
                        }
                        .id(s.id)
                    }
                }
                .padding()
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("C# cheat sheet")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Chips that jump to a section.
    private func jumpBar(_ proxy: ScrollViewProxy) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CheatSheetSection.all) { s in
                    Button(s.title) { withAnimation { proxy.scrollTo(s.id, anchor: .top) } }
                        .buttonStyle(.bordered)
                        .font(.caption)
                }
            }
        }
    }
}
