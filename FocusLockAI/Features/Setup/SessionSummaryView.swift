import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SessionSummaryView: View {
    let session: StudySession

    @Environment(\.dismiss)
    private var dismiss

    @State private var exportError = ""

    private var masteredConcepts: [String] {
        Array(
            Set(
                session.flashcards
                    .filter {
                        $0.answeredCorrectly
                        && $0.confidence >= 2
                    }
                    .map(\.concept)
            )
        )
        .sorted()
    }

    var body: some View {
        VStack(spacing: 26) {
            ZStack {
                Circle()
                    .fill(FL.accent.opacity(0.12))
                    .frame(width: 84, height: 84)

                Image(
                    systemName: session.completed
                        ? "checkmark.seal.fill"
                        : "clock.badge.checkmark"
                )
                .font(.system(size: 36))
                .foregroundStyle(
                    session.completed
                        ? FL.success
                        : FL.accentLight
                )
            }

            VStack(spacing: 8) {
                Text(
                    session.completed
                        ? "Session complete."
                        : "Progress saved."
                )
                .font(
                    .system(
                        size: 28,
                        weight: .semibold
                    )
                )

                Text(
                    "Small sessions build lasting knowledge."
                )
                .foregroundStyle(FL.secondaryText)
            }

            HStack(spacing: 12) {
                statistic(
                    value: "\(session.focusedSeconds / 60)m",
                    label: "Focused"
                )

                statistic(
                    value: session.totalAnswers > 0
                        ? "\(Int(session.accuracy * 100))%"
                        : "—",
                    label: "Accuracy"
                )

                statistic(
                    value: "\(masteredConcepts.count)",
                    label: "Confident concepts"
                )
            }

            if !masteredConcepts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionCaption("Strong concepts")

                    ForEach(
                        masteredConcepts.prefix(6),
                        id: \.self
                    ) { concept in
                        Label(
                            concept,
                            systemImage: "checkmark.circle"
                        )
                        .foregroundStyle(FL.success)
                    }
                }
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
            }

            HStack {
                Button {
                    exportMarkdown()
                } label: {
                    Label(
                        "Export Markdown",
                        systemImage: "doc.text"
                    )
                }

                Button {
                    exportAnki()
                } label: {
                    Label(
                        "Anki CSV",
                        systemImage: "rectangle.stack"
                    )
                }
                .disabled(session.flashcards.isEmpty)
            }
            .buttonStyle(.bordered)

            if !exportError.isEmpty {
                Text(exportError)
                    .font(.caption)
                    .foregroundStyle(FL.danger)
            }

            Button {
                dismiss()
            } label: {
                Text("Done")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(32)
        .frame(width: 540)
        .background(FL.canvas)
        .preferredColorScheme(.dark)
    }

    private func statistic(
        value: String,
        label: String
    ) -> some View {
        VStack(spacing: 7) {
            Text(value)
                .font(
                    .system(
                        size: 24,
                        weight: .semibold
                    )
                )
                .monospacedDigit()

            Text(label)
                .font(.caption)
                .foregroundStyle(FL.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 19)
        .flSurface(radius: 12)
    }

    private func exportMarkdown() {
        var result = """
        # FocusLock Study Session

        Date: \(session.startedAt.formatted())
        Focused: \(session.focusedSeconds / 60) minutes
        Completed: \(session.completed ? "Yes" : "No")
        Quiz accuracy: \(session.correctAnswers)/\(session.totalAnswers)

        ## Scratchpad

        \(session.scratchpad)


        """

        for note in session.notes {
            result += """

            ## \(note.title)

            \(note.content)

            """
        }

        for work in session.submissions {
            result += """

            ## Work feedback

            \(work.feedback)

            """
        }

        for card in session.flashcards {
            result += """

            ## \(card.concept)

            **Question:** \(card.front)

            **Answer:** \(card.back)

            """
        }

        save(
            result,
            filename: "FocusLock-Session.md",
            type: UTType(filenameExtension: "md")
                ?? .plainText
        )
    }

    private func exportAnki() {
        let rows = session.flashcards.map { card in
            "\(csvField(card.front)),\(csvField(card.back))"
        }

        save(
            rows.joined(separator: "\r\n"),
            filename: "FocusLock-Flashcards.csv",
            type: .commaSeparatedText
        )
    }

    private func csvField(
        _ string: String
    ) -> String {
        let escaped = string
            .replacingOccurrences(
                of: "\"",
                with: "\"\""
            )

        return "\"\(escaped)\""
    }

    private func save(
        _ text: String,
        filename: String,
        type: UTType
    ) {
        let panel = NSSavePanel()

        panel.nameFieldStringValue = filename

        panel.allowedContentTypes = [type]

        panel.canCreateDirectories = true

        guard
            panel.runModal() == .OK,
            let url = panel.url
        else {
            return
        }

        do {
            try text.write(
                to: url,
                atomically: true,
                encoding: .utf8
            )
        } catch {
            exportError = error.localizedDescription
        }
    }
}
