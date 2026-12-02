import SwiftUI

extension FocusedValues {
    @Entry var viewer: Viewer?
    @Entry var session: DocumentSession?
}

struct AppCommands: Commands {
    @FocusedValue(\.viewer) private var viewer
    @FocusedValue(\.session) private var session

    private var canEdit: Bool { viewer != nil && session?.canEdit == true }
    private var canRead: Bool {
        viewer != nil && session?.canReadAnnotations == true
    }

    /// The main window rather than the key one: while a formula is being
    /// written, its editor is key.
    private func closeFrontWindow() {
        (NSApp.mainWindow ?? NSApp.keyWindow)?.performClose(nil)
    }

    private func brush(_ tool: AnnotationEditor.Tool) -> Binding<Bool> {
        Binding {
            viewer?.editor.tool == tool
        } set: { _ in
            viewer?.editor.toggleTool(tool)
        }
    }

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { SettingsWindow.shared.show() }
                .keyboardShortcut(",")
        }

        // Replaces Save As, Duplicate, Rename and Revert, and the standard
        // Close. Annotations are saved in their own store, and page changes
        // are written as they're made.
        CommandGroup(replacing: .saveItem) {
            Button("Close") { closeFrontWindow() }
                .keyboardShortcut("w")
            Button("Save") { Task { await session?.flush() } }
                .keyboardShortcut("s")
                .disabled(session == nil)
            Button("Browse All Versions…") { viewer?.showVersions() }
                .disabled(!canRead)
            Divider()
            Button("Export…") { viewer?.export() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!canRead)
            Button(
                session?.quickExportURL.map {
                    "Quick Export to “\($0.lastPathComponent)”"
                } ?? "Quick Export"
            ) { viewer?.quickExport() }
            .keyboardShortcut("e", modifiers: [.command, .option, .shift])
            .disabled(!canRead || session?.quickExportURL == nil)
            Divider()
            Button("Relink Annotations…") {
                session?.isShowingRelinkSheet = true
            }
            .disabled(session?.canRelink != true)
            Button("Reveal Data Folder in Finder") {
                Persistence.revealDataFolder(of: session)
            }
        }

        CommandGroup(replacing: .textEditing) {
            Button("Find…") { viewer?.focusSearchField() }
                .keyboardShortcut("f")
            Button("Find Next") { viewer?.nextMatch() }
                .keyboardShortcut("g")
            Button("Find Previous") { viewer?.previousMatch() }
                .keyboardShortcut("g", modifiers: [.command, .shift])
        }

        CommandMenu("Annotate") {
            Group {
                Toggle("Highlighter", isOn: brush(.highlight))
                    .keyboardShortcut("h", modifiers: [.control, .command])
                Toggle("Underliner", isOn: brush(.underline))
                    .keyboardShortcut("u", modifiers: [.control, .command])
                Toggle("Note Tool", isOn: brush(.note))
                    .keyboardShortcut("n", modifiers: [.control, .command])
                Button("New Formula") { viewer?.editor.addFormula() }
                    .keyboardShortcut("l", modifiers: [.control, .command])
                Button("New Text Box") { viewer?.editor.addTextBox() }
                    .keyboardShortcut("t", modifiers: [.control, .command])
                Button("Insert Image…") { viewer?.editor.chooseImage() }
                    .keyboardShortcut("i", modifiers: [.control, .command])
                Button("Next Colour") {
                    viewer?.editor.cycleColor(backwards: false)
                }
                .keyboardShortcut(.tab, modifiers: .option)
                Button("Previous Colour") {
                    viewer?.editor.cycleColor(backwards: true)
                }
                .keyboardShortcut(.tab, modifiers: [.option, .shift])
            }
            .disabled(!canEdit)
            Divider()
            Button("Delete Annotation") { viewer?.editor.deleteSelection() }
                .disabled(!canEdit || session?.selection == nil)
            Divider()
            Button("LaTeX Commands…") {
                SettingsWindow.shared.show(.latexCommands)
            }
        }

        CommandGroup(after: .windowArrangement) {
            Button("Open in New Tab") { viewer?.openInNewTab() }
                .disabled(viewer == nil)
        }

        CommandGroup(after: .toolbar) {
            Button("Actual Size") { viewer?.actualSize() }
                .keyboardShortcut("0")
            Button("Zoom In") { viewer?.zoomIn() }
                .keyboardShortcut("+")
            Button("Zoom Out") { viewer?.zoomOut() }
                .keyboardShortcut("-")
            Button("Zoom to Fit") { viewer?.zoomToFit() }
                .keyboardShortcut("9")
            Divider()
            Button("Go to Page…") { viewer?.choosePage() }
                .keyboardShortcut("g", modifiers: [.option, .command])
                .disabled(viewer == nil)
            Button(
                viewer?.isFavourite == true
                    ? "Remove from Favourites" : "Add to Favourites"
            ) { viewer?.toggleFavourite() }
            .disabled(viewer?.canMarkFavourites != true)
            Divider()
        }
    }
}
