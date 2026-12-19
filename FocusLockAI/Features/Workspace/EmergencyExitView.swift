import SwiftUI
import AppKit

struct EmergencyExitView: View {
    let manager: WindowLockManager

    @State private var challenge =
        EmergencyExitView.generateChallenge()

    @State private var entered = ""

    private static func generateChallenge() -> String {
        let characters = Array(
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
        )

        var generator = SystemRandomNumberGenerator()

        return String(
            (0..<32).map { _ in
                characters.randomElement(
                    using: &generator
                )!
            }
        )
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.65)
                .ignoresSafeArea()

            VStack(spacing: 23) {
                Image(systemName: "lock.open")
                    .font(.system(size: 30))
                    .foregroundStyle(FL.warning)

                VStack(spacing: 8) {
                    Text("Leave your focus session?")
                        .font(.system(
                            size: 23,
                            weight: .semibold
                        ))

                    Text(
                        "\(manager.formattedTime) remaining"
                    )
                    .foregroundStyle(FL.secondaryText)
                }

                Text(
                    "Take a moment. If you still want to leave, type the characters below."
                )
                .multilineTextAlignment(.center)
                .foregroundStyle(FL.secondaryText)

                Text(challenge)
                    .font(
                        .system(
                            size: 17,
                            weight: .medium,
                            design: .monospaced
                        )
                    )
                    .tracking(1.2)
                    .foregroundStyle(FL.accentLight)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .background(
                        FL.canvas,
                        in: RoundedRectangle(
                            cornerRadius: 10
                        )
                    )
                    .textSelection(.disabled)

                VStack(alignment: .leading, spacing: 9) {
                    ManualEntryField(
                        text: $entered
                    )
                    .frame(height: 28)
                    .padding(12)
                    .background(
                        FL.canvas,
                        in: RoundedRectangle(
                            cornerRadius: 10
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(
                                entered == challenge
                                    ? FL.success
                                    : FL.border
                            )
                    )

                    HStack {
                        Text("Manual entry only")
                            .foregroundStyle(FL.muted)

                        Spacer()

                        Text("\(entered.count) / 32")
                            .monospacedDigit()
                            .foregroundStyle(
                                entered == challenge
                                    ? FL.success
                                    : FL.muted
                            )
                    }
                    .font(.caption)
                }

                Button {
                    manager.showEmergencyExit = false

                } label: {
                    Text("Return to studying")
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.cancelAction)

                Button(
                    "End session early",
                    role: .destructive
                ) {
                    manager.finish(completed: false)
                }
                .disabled(entered != challenge)

                Divider()

                Button {
                    manager.finish(completed: false)
                } label: {
                    Label(
                        "End session immediately",
                        systemImage: "arrow.exit"
                    )
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(
                    "Emergency recovery: end this focus session immediately"
                )
                .help(
                    "Ends the focus session now without typing the challenge. Saved progress is kept."
                )

                Text(
                    "Immediate emergency recovery: ⌃⇧⌘L while FocusLock is active."
                )
                .font(.caption)
                .foregroundStyle(FL.muted)
                .multilineTextAlignment(.center)
            }
            .padding(32)
            .frame(width: 525)
            .background(
                .ultraThinMaterial,
                in: RoundedRectangle(
                    cornerRadius: 22,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(FL.border)
            )
            .shadow(
                color: .black.opacity(0.4),
                radius: 40,
                y: 16
            )
        }
    }
}

final class ManualOnlyTextView: NSTextView {
    override func paste(_ sender: Any?) {
        NSSound.beep()
    }

    override func pasteAsPlainText(_ sender: Any?) {
        NSSound.beep()
    }

    override func pasteAsRichText(_ sender: Any?) {
        NSSound.beep()
    }

    override func readSelection(
        from pboard: NSPasteboard,
        type: NSPasteboard.PasteboardType
    ) -> Bool {
        false
    }

    override func performKeyEquivalent(
        with event: NSEvent
    ) -> Bool {
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers?
            .lowercased() == "v" {
            NSSound.beep()
            return true
        }

        return super.performKeyEquivalent(
            with: event
        )
    }

    override func menu(
        for event: NSEvent
    ) -> NSMenu? {
        nil
    }
}

struct ManualEntryField: NSViewRepresentable {
    @Binding var text: String

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ManualEntryField

        init(parent: ManualEntryField) {
            self.parent = parent
        }

        func textDidChange(
            _ notification: Notification
        ) {
            guard
                let editor =
                    notification.object as? NSTextView
            else {
                return
            }

            parent.text = editor.string
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            guard let replacementString else {
                return true
            }

            if replacementString.isEmpty {
                return true
            }

            guard replacementString.count == 1 else {
                return false
            }

            guard replacementString.unicodeScalars
                .allSatisfy({
                    CharacterSet.alphanumerics.contains($0)
                })
            else {
                return false
            }

            let newLength =
                (textView.string as NSString).length
                - affectedCharRange.length
                + (replacementString as NSString).length

            return newLength <= 32
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(
        context: Context
    ) -> NSTextView {
        let view = ManualOnlyTextView()

        view.delegate = context.coordinator

        view.isEditable = true
        view.isSelectable = true
        view.isRichText = false

        view.drawsBackground = false

        view.font = .monospacedSystemFont(
            ofSize: 16,
            weight: .regular
        )

        view.textColor = .white
        view.insertionPointColor = .white

        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false

        view.textContainerInset = NSSize(
            width: 0,
            height: 4
        )

        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.maximumNumberOfLines = 1

        view.unregisterDraggedTypes()

        DispatchQueue.main.async {
            view.window?.makeFirstResponder(view)
        }

        return view
    }

    func updateNSView(
        _ view: NSTextView,
        context: Context
    ) {
        context.coordinator.parent = self

        if view.string != text {
            view.string = text
        }
    }
}
