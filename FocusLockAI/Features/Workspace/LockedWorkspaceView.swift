import SwiftUI
import AppKit

struct LockedWorkspaceView: View {
    @Bindable var store: StudyStore

    @State private var keyboardMonitor: Any?

    var body: some View {
        ZStack {
            FL.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                WorkspaceHUD(store: store)

                Rectangle()
                    .fill(FL.border)
                    .frame(height: 1)

                HSplitView {
                    NotesReaderView(
                        store: store
                    )
                    .frame(
                        minWidth: 340,
                        idealWidth: 600
                    )

                    TutorView(
                        store: store
                    )
                    .frame(
                        minWidth: 420,
                        idealWidth: 570
                    )
                }
            }
            .disabled(
                store.lock.showEmergencyExit
            )

            if store.showScratchpad {
                scratchpad
                    .transition(
                        .scale(
                            scale: 0.96,
                            anchor: .topTrailing
                        )
                        .combined(with: .opacity)
                    )
            }

            if store.lock.showEmergencyExit {
                EmergencyExitView(
                    manager: store.lock
                )
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .foregroundStyle(FL.primaryText)
        .preferredColorScheme(.dark)
        .tint(FL.accent)
        .animation(
            FL.spring,
            value: store.showScratchpad
        )
        .animation(
            FL.spring,
            value: store.lock.showEmergencyExit
        )
        .onAppear {
            installShortcuts()
        }
        .onDisappear {
            removeShortcuts()
        }
        .alert(
            "FocusLock",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { visible in
                    if !visible {
                        store.errorMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                store.errorMessage = nil
            }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private var scratchpad: some View {
        VStack {
            HStack {
                Spacer()

                VStack(spacing: 14) {
                    HStack {
                        Label(
                            "Quick capture",
                            systemImage: "square.and.pencil"
                        )
                        .font(.headline)

                        Spacer()

                        Text("⌘J")
                            .foregroundStyle(FL.muted)

                        Button {
                            store.showScratchpad = false
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(IconButtonStyle())
                    }

                    TextEditor(
                        text: $store.scratchpad
                    )
                    .font(.system(size: 15))
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(
                        FL.canvas.opacity(0.6),
                        in: RoundedRectangle(
                            cornerRadius: 10
                        )
                    )
                }
                .padding(18)
                .frame(width: 380, height: 315)
                .background(
                    .ultraThinMaterial,
                    in: RoundedRectangle(
                        cornerRadius: 18
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(FL.border)
                )
                .shadow(
                    color: .black.opacity(0.35),
                    radius: 30,
                    y: 14
                )
            }

            Spacer()
        }
        .padding(.top, 82)
        .padding(.trailing, 22)
    }

    private func installShortcuts() {
        guard keyboardMonitor == nil else {
            return
        }

        keyboardMonitor =
            NSEvent.addLocalMonitorForEvents(
                matching: .keyDown
            ) { event in

                guard
                    store.lock.isActive,
                    !store.lock.showEmergencyExit
                else {
                    return event
                }

                let flags =
                    event.modifierFlags.intersection(
                        .deviceIndependentFlagsMask
                    )

                guard flags == .command else {
                    return event
                }

                switch event.charactersIgnoringModifiers?
                    .lowercased() {

                case "1":
                    store.switchMode(.grade)

                case "2":
                    store.switchMode(.quiz)

                case "3":
                    store.switchMode(.explain)

                case "4":
                    store.switchMode(.feynman)

                case "j":
                    store.showScratchpad.toggle()

                case "v":
                    let pasteboard = NSPasteboard.general

                    let containsImage =
                        pasteboard.canReadObject(
                            forClasses: [NSImage.self],
                            options: nil
                        )

                    guard containsImage else {
                        return event
                    }

                    store.switchMode(.grade)
                    store.pasteImage()

                case "e":
                    guard
                        store.mode != .feynman,
                        let textView =
                            NSApp.keyWindow?.firstResponder
                                as? NSTextView,

                        !textView.isEditable
                    else {
                        return event
                    }

                    let range = textView.selectedRange()

                    guard
                        range.length > 0,
                        range.location != NSNotFound
                    else {
                        return event
                    }

                    let selectedText =
                        (textView.string as NSString)
                            .substring(with: range)

                    store.switchMode(.explain)

                    store.prompt = """
                    Explain this excerpt from my notes:

                    \(selectedText)
                    """

                    store.ask()

                default:
                    return event
                }

                return nil
            }
    }

    private func removeShortcuts() {
        if let keyboardMonitor {
            NSEvent.removeMonitor(
                keyboardMonitor
            )

            self.keyboardMonitor = nil
        }
    }
}

struct WorkspaceHUD: View {
    @Bindable var store: StudyStore

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    FL.elevated

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    FL.accent,
                                    FL.accentLight
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(
                            width: geometry.size.width
                                * store.lock.progress
                        )
                        .shadow(
                            color: FL.accent,
                            radius: 8
                        )
                        .animation(
                            .linear(duration: 0.35),
                            value: store.lock.progress
                        )
                }
            }
            .frame(height: 3)

            HStack(spacing: 18) {
                FocusLogo()

                Divider()
                    .frame(height: 22)

                HStack(spacing: 10) {
                    Circle()
                        .fill(
                            store.lock.isIdle
                                ? FL.warning
                                : FL.success
                        )
                        .frame(width: 7, height: 7)

                    Text(store.lock.formattedTime)
                        .font(
                            .system(
                                size: 25,
                                weight: .medium,
                                design: .rounded
                            )
                        )
                        .monospacedDigit()
                        .shadow(
                            color: FL.accent.opacity(0.45),
                            radius: 15
                        )
                        .contentTransition(
                            .numericText()
                        )

                    if store.lock.isIdle {
                        Text("Idle · paused")
                            .font(.caption)
                            .foregroundStyle(FL.warning)
                    }
                }

                Spacer()

                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(FL.accentLight)

                    Text(store.model)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    FL.elevated,
                    in: Capsule()
                )

                Text(store.estimatedCost)
                    .font(
                        .system(
                            size: 12,
                            design: .monospaced
                        )
                    )
                    .foregroundStyle(FL.secondaryText)
                    .help(
                        "Approximate cost only. Provider billing may differ."
                    )

                Button {
                    store.showScratchpad.toggle()
                } label: {
                    Image(
                        systemName: "square.and.pencil"
                    )
                }
                .buttonStyle(IconButtonStyle())
                .help("Quick capture · ⌘J")

                Button {
                    store.lock.requestExit()
                } label: {
                    Label(
                        "Exit",
                        systemImage:
                            "rectangle.portrait.and.arrow.right"
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(FL.danger)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        FL.danger.opacity(0.07),
                        in: RoundedRectangle(
                            cornerRadius: 8
                        )
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .frame(height: 66)
        }
        .background(FL.canvas)
    }
}

struct NotesReaderView: View {
    @Bindable var store: StudyStore

    private var hiddenForRecall: Bool {
        store.mode == .feynman
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SectionCaption("Reference notes")

                Spacer()

                Text(
                    "\(store.referenceText.count.formatted()) characters"
                )
                .font(.caption)
                .foregroundStyle(FL.muted)
            }
            .padding(.horizontal, 26)
            .frame(height: 58)

            ZStack {
                MarkdownNotesReader(
                    text: store.referenceText
                )
                .padding(.horizontal, 22)
                .blur(
                    radius: hiddenForRecall ? 14 : 0
                )
                .allowsHitTesting(!hiddenForRecall)
                .accessibilityHidden(hiddenForRecall)

                if hiddenForRecall {
                    FL.canvas.opacity(0.38)

                    VStack(spacing: 14) {
                        Image(
                            systemName: "brain.head.profile"
                        )
                        .font(.system(size: 34))
                        .foregroundStyle(FL.accentLight)

                        Text("Trust your memory.")
                            .font(
                                .system(
                                    size: 20,
                                    weight: .semibold
                                )
                            )

                        Text(
                            "Your notes are hidden during recall."
                        )
                        .foregroundStyle(FL.secondaryText)
                    }
                    .padding(30)
                    .background(
                        .ultraThinMaterial,
                        in: RoundedRectangle(
                            cornerRadius: 18
                        )
                    )
                }
            }
            .animation(
                FL.spring,
                value: hiddenForRecall
            )

            HStack {
                Image(systemName: "text.cursor")

                Text("Select a passage to explain")

                Spacer()

                Text("⌘E")
                    .font(
                        .system(
                            size: 12,
                            design: .monospaced
                        )
                    )
            }
            .font(.caption)
            .foregroundStyle(FL.muted)
            .padding(.horizontal, 26)
            .frame(height: 44)
        }
        .background(FL.canvas)
    }
}

struct MarkdownNotesReader: NSViewRepresentable {
    let text: String

    final class Coordinator {
        var displayedText = ""
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(
        context: Context
    ) -> NSScrollView {
        let scroll = NSScrollView()

        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        let reader = NSTextView()

        reader.isEditable = false
        reader.isSelectable = true
        reader.isRichText = true
        reader.drawsBackground = false

        reader.isVerticallyResizable = true
        reader.isHorizontallyResizable = false

        reader.autoresizingMask = [.width]

        reader.minSize = .zero

        reader.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )

        reader.textContainerInset = NSSize(
            width: 14,
            height: 16
        )

        reader.textContainer?.widthTracksTextView = true

        reader.textContainer?.containerSize = NSSize(
            width: 600,
            height: CGFloat.greatestFiniteMagnitude
        )

        reader.selectedTextAttributes = [
            .backgroundColor:
                NSColor.systemIndigo.withAlphaComponent(0.45),

            .foregroundColor:
                NSColor.white
        ]

        scroll.documentView = reader

        return scroll
    }

    func updateNSView(
        _ scroll: NSScrollView,
        context: Context
    ) {
        guard
            context.coordinator.displayedText != text,
            let reader = scroll.documentView as? NSTextView
        else {
            return
        }

        context.coordinator.displayedText = text

        let result = NSMutableAttributedString(
            string: ""
        )

        let lines = text.components(
            separatedBy: .newlines
        )

        for line in lines {
            let heading = line.hasPrefix("# ")
            let subheading = line.hasPrefix("## ")

            let displayed: String

            if heading {
                displayed = String(line.dropFirst(2))
            } else if subheading {
                displayed = String(line.dropFirst(3))
            } else {
                displayed = line
            }

            let font: NSFont

            if heading {
                font = .systemFont(
                    ofSize: 24,
                    weight: .semibold
                )
            } else if subheading {
                font = .systemFont(
                    ofSize: 18,
                    weight: .semibold
                )
            } else {
                font = .systemFont(
                    ofSize: 16,
                    weight: .regular
                )
            }

            let paragraph = NSMutableParagraphStyle()

            paragraph.lineSpacing = 6

            paragraph.paragraphSpacing =
                heading || subheading ? 14 : 5

            let attributed = NSMutableAttributedString(
                string: displayed + "\n",
                attributes: [
                    .font: font,

                    .foregroundColor:
                        NSColor(
                            calibratedWhite:
                                heading ? 0.98 : 0.84,
                            alpha: 1
                        ),

                    .paragraphStyle: paragraph
                ]
            )

            result.append(attributed)
        }

        reader.textStorage?.setAttributedString(
            result
        )

        reader.scrollToBeginningOfDocument(nil)
    }
}
