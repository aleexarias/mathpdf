import MathPDFCore
import PDFKit
import SwiftUI

/// The Favourites sidebar: the favourite pages, in page order, each a
/// thumbnail with its number. A click goes to the page.
struct FavouritesSidebar: View {
    let session: DocumentSession
    let viewer: Viewer

    var body: some View {
        let pages =
            session.pageIdentity.map {
                FavouritesStore.shared.favourites.indices(in: $0)
            } ?? []
        if pages.isEmpty {
            ContentUnavailableView {
                Label("No Favourites", systemImage: "bookmark")
            } description: {
                Text("Mark a page with the bookmark at the top right.")
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(pages, id: \.self) { index in
                        row(index)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func row(_ index: Int) -> some View {
        let isCurrent = index == viewer.pageIndex
        return VStack(spacing: 4) {
            FavouriteThumbnail(
                page: viewer.pdfView.document?.page(at: index),
                annotations: session.annotations.filter {
                    $0.pageIndex == index
                })
            Text("\(index + 1)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(
            isCurrent
                ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor)
                : .clear,
            in: RoundedRectangle(cornerRadius: 8)
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { viewer.go(toPage: index) }
        .contextMenu {
            Button("Remove from Favourites") {
                FavouritesStore.shared.toggle(page: index, of: session)
            }
        }
    }
}

/// A page drawn small, as in the Pages sidebar, and again when it or its
/// annotations change.
private struct FavouriteThumbnail: View {
    let page: PDFPage?
    let annotations: [Annotation]
    @State private var image: NSImage?
    @State private var drawnPage: PDFPage?

    private static let maxSize = CGSize(width: 120, height: 130)
    /// Typing changes a page's annotations with every key, so a page already
    /// drawn is drawn again once that pauses.
    private static let redrawDelay = Duration.milliseconds(300)

    private struct Content: Equatable {
        let page: PDFPage?
        let annotations: [Annotation]
    }

    private var size: CGSize {
        let bounds = page?.bounds(for: .cropBox).size ?? .usLetter
        let scale = min(
            Self.maxSize.width / bounds.width,
            Self.maxSize.height / bounds.height)
        return CGSize(
            width: bounds.width * scale, height: bounds.height * scale)
    }

    var body: some View {
        let size = size
        Group {
            if let image {
                Image(nsImage: image).resizable()
            } else {
                Color.white
            }
        }
        .frame(width: size.width, height: size.height)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        .task(id: Content(page: page, annotations: annotations)) {
            if drawnPage === page {
                try? await Task.sleep(for: Self.redrawDelay)
                guard !Task.isCancelled else { return }
            }
            drawnPage = page
            image = page?.thumbnail(
                of: CGSize(width: size.width * 2, height: size.height * 2),
                for: .cropBox)
        }
    }
}
