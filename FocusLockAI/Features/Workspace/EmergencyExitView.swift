import SwiftUI
import AppKit

/// Ending a normal session is one deliberate choice. Deep Focus is the mode with friction.
struct EmergencyExitView: View {
    let manager: WindowLockManager

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Text("End this session?")
                    .font(.system(size: 23, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)

                Text("\(manager.formattedTime) left. Your focused time, notes and quiz answers are kept.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(FL.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    manager.showEmergencyExit = false
                } label: {
                    Text("Keep studying")
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.cancelAction)

                Button("End session", role: .destructive) {
                    manager.finish(completed: false)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Text("⌃⇧⌘L ends a session at any time.")
                    .font(.caption)
                    .foregroundStyle(FL.muted)
            }
            .padding(32)
            .frame(width: 440)
            .flSurface(radius: 18)
            .shadow(color: .black.opacity(0.3), radius: 30, y: 12)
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

