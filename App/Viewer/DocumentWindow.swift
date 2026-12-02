import PDFKit
import SwiftUI

/// The content of one document window. The session is created once, when the
/// window appears, so SwiftUI re-creating this view never re-creates (or
/// re-loads) the document.
struct DocumentWindow: View {
    let file: PDFFile
    let fileURL: URL?
    @State private var session: DocumentSession?
    @State private var viewer: Viewer?

    var body: some View {
        Group {
            if let session, let viewer {
                DocumentView(session: session, viewer: viewer)
            } else if case .failed(let message)? = session?.phase {
                ContentUnavailableView(
                    "Can't Open PDF", systemImage: "doc.questionmark",
                    description: Text(message))
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 600, minHeight: 400)
        .background(OpensAsTab())
        .toolbarHiddenInFullScreen()
        .task {
            guard session == nil else { return }
            let data =
                fileURL.flatMap(OpenDocuments.shared.shownData) ?? file.data
            let session = DocumentSession(data: data, fileURL: fileURL)
            self.session = session
            if let pdf = session.pdf {
                viewer = Viewer(document: pdf, session: session)
            }
            await session.load()
            // detach the read-only document's undo manager early
            _ = viewer?.editor.windowUndoManager()
        }
        .onDisappear {
            ViewStateStore.shared.flush()
            viewer?.editor.closeEditor()
            viewer?.closeVersions()
            // SwiftUI keeps the last closed window's objects until another
            // document has the focus; its rendered pages needn't stay too.
            viewer?.pdfView.document = nil
            if let session { OpenDocuments.shared.windowClosed(session) }
        }
    }
}

/// Has its window join the front document window as a tab, which macOS's
/// own setting does only in full screen. A full-screen window takes no tabs,
/// so a document opened next to one gets a full screen of its own: once a tab
/// of a full-screen window closes, its toolbar, hidden there, no longer comes
/// back on hover.
private struct OpensAsTab: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { TabbingView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class TabbingView: NSView {
        override func viewWillMove(toWindow window: NSWindow?) {
            super.viewWillMove(toWindow: window)
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            window.tabbingMode = .preferred
            for (name, action) in [
                (
                    NSWindow.willEnterFullScreenNotification,
                    #selector(willEnterFullScreen(_:))
                ),
                (
                    NSWindow.didExitFullScreenNotification,
                    #selector(didExitFullScreen(_:))
                ),
            ] {
                NotificationCenter.default.addObserver(
                    self, selector: action, name: name, object: window)
            }
        }

        @objc private func willEnterFullScreen(_ notification: Notification) {
            (notification.object as? NSWindow)?.tabbingMode = .disallowed
        }

        @objc private func didExitFullScreen(_ notification: Notification) {
            (notification.object as? NSWindow)?.tabbingMode = .preferred
        }
    }
}

private struct DocumentView: View {
    let session: DocumentSession
    let viewer: Viewer
    @State private var sidebar = SidebarContent.pages
    @State private var isHintVisible = false

    private enum SidebarContent: String, CaseIterable {
        case pages = "Pages"
        case annotations = "Annotations"
        case favourites = "Favourites"

        var symbol: String {
            switch self {
            case .pages: "rectangle.portrait.on.rectangle.portrait"
            case .annotations: "highlighter"
            case .favourites: "bookmark"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                IconSegments(
                    segments: SidebarContent.allCases.map {
                        .init(value: $0, name: $0.rawValue, symbol: $0.symbol)
                    },
                    selection: $sidebar
                )
                .padding(8)
                // Filling the sidebar keeps the switcher at the top when a
                // list is empty.
                Group {
                    switch sidebar {
                    case .pages: PageSidebarView(sidebar: viewer.sidebar)
                    case .annotations:
                        AnnotationList(session: session, editor: viewer.editor)
                    case .favourites:
                        FavouritesSidebar(session: session, viewer: viewer)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            }
            .animation(.smooth(duration: 0.25), value: sidebar)
            .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 320)
        } detail: {
            // The page reaches under the translucent toolbar and sidebar: it
            // starts clear of them and can be scrolled underneath.
            PDFKitView(pdfView: viewer.pdfView)
                .ignoresSafeArea()
                .safeAreaInset(edge: .top, spacing: 0) {
                    // The search results and the bookmark hang below the
                    // banners, never over them. They float over the page
                    // rather than sit in the toolbar: a toolbar that grows
                    // during a search pushes the search field into the
                    // overflow menu.
                    NoticeBar(session: session)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .bottomTrailing) {
                            HStack(alignment: .top, spacing: 0) {
                                SearchResultsBar(viewer: viewer)
                                FavouriteButton(viewer: viewer)
                            }
                            .alignmentGuide(.bottom) { $0[.top] }
                        }
                }
                .overlay(alignment: .bottom) {
                    if isHintVisible, let tool = viewer.editor.tool {
                        Text(
                            """
                            \(tool.name) mode selected. Press ESC to exit \
                            mode.
                            """
                        )
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(16)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    }
                }
                .task(id: viewer.editor.tool) {
                    guard viewer.editor.tool != nil else {
                        return isHintVisible = false
                    }
                    withAnimation(.easeIn(duration: 0.2)) {
                        isHintVisible = true
                    }
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.6)) {
                        isHintVisible = false
                    }
                }
        }
        .toolbar { toolbar }
        .navigationSubtitle(subtitle)
        .onChange(of: session.saveStatus) {
            viewer.pdfView.window?.isDocumentEdited =
                session.saveStatus != .saved
        }
        .focusedSceneValue(\.viewer, viewer)
        .focusedSceneValue(\.session, session)
        .sheet(isPresented: Bindable(session).isShowingRelinkSheet) {
            RelinkSheet(session: session)
        }
        .dropDestination(for: URL.self) { urls, _ in
            let pdfs = urls.filter { $0.pathExtension.lowercased() == "pdf" }
            for url in pdfs {
                NSDocumentController.shared.openDocument(
                    withContentsOf: url, display: true
                ) { _, _, _ in }
            }
            return !pdfs.isEmpty
        }
    }

    private var subtitle: String {
        switch session.saveStatus {
        case .saved: ""
        case .edited: "Edited"
        case .failed: "Not Saved"
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button(action: viewer.choosePage) {
                Text("Page \(viewer.pageIndex + 1) of \(viewer.pageCount)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .padding(.horizontal, 8)
            }
            .help("Go to Page… (⌥⌘G)")
            .popover(isPresented: Bindable(viewer).isChoosingPage) {
                GoToPageView(viewer: viewer)
            }
        }
        ToolbarItemGroup {
            AnnotationTools(session: session, editor: viewer.editor)
        }
        ToolbarItem {
            ControlGroup {
                Button("Zoom Out", systemImage: "minus.magnifyingglass") {
                    viewer.zoomOut()
                }
                .help("Zoom Out")
                Button(
                    "Zoom to Fit",
                    systemImage: "arrow.up.left.and.arrow.down.right"
                ) { viewer.zoomToFit() }
                .help("Fit the width, or a whole page (⌘9)")
                Button("Zoom In", systemImage: "plus.magnifyingglass") {
                    viewer.zoomIn()
                }
                .help("Zoom In")
            }
        }
        ToolbarItem {
            SearchField(viewer: viewer)
                .frame(width: 160)
        }
    }
}

extension View {
    /// The modifier needs macOS 15; on 14 the toolbar stays in full screen.
    @ViewBuilder
    fileprivate func toolbarHiddenInFullScreen() -> some View {
        if #available(macOS 15, *) {
            windowToolbarFullScreenVisibility(.onHover)
        } else {
            self
        }
    }
}
