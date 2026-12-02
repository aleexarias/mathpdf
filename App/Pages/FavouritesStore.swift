import Foundation
import MathPDFCore

/// The favourite pages of every PDF, shared by all windows, so a page marked
/// in one shows in the others. Each change is written to the data folder. If
/// the file there can't be read, favourites work for this session but nothing
/// is written over it.
@MainActor @Observable
final class FavouritesStore {
    static let shared = FavouritesStore(
        file: FavouritePagesFile(rootURL: Persistence.store.rootURL))

    private(set) var favourites: FavouritePages
    @ObservationIgnored private let file: FavouritePagesFile
    @ObservationIgnored private let canWrite: Bool
    @ObservationIgnored private var lastWrite: Task<Void, Never>?

    init(file: FavouritePagesFile) {
        self.file = file
        do {
            favourites = try file.read()
            canWrite = true
        } catch {
            favourites = FavouritePages()
            canWrite = false
        }
    }

    func contains(page index: Int, of identity: PageIdentity) -> Bool {
        identity.pageIDs.indices.contains(index)
            && favourites.contains(
                identity.pageIDs[index], of: identity.documentID)
    }

    func toggle(page index: Int, of session: DocumentSession) {
        guard let identity = session.pageIdentity,
            let hash = session.annotationSet?.documentHash,
            identity.pageIDs.indices.contains(index)
        else { return }
        favourites.toggle(identity.pageIDs[index], of: identity.documentID)
        guard canWrite else { return }
        let favourites = favourites, file = file, previous = lastWrite
        lastWrite = Task.detached(priority: .utility) {
            // the page IDs a favourite refers to have to last as long as it
            await Persistence.store.keepPageIdentity(
                identity, documentHash: hash)
            await previous?.value
            try? file.write(favourites)
        }
    }

    /// Waits for the last change to be written, before quitting.
    func flush() async {
        await lastWrite?.value
    }
}

extension Viewer {
    /// Not while the PDF is locked: its pages aren't shown.
    var canMarkFavourites: Bool {
        session.pageIdentity != nil && !session.isLocked
    }

    /// Whether the page on screen is a favourite.
    var isFavourite: Bool {
        session.pageIdentity.map {
            FavouritesStore.shared.contains(page: pageIndex, of: $0)
        } ?? false
    }

    func toggleFavourite() {
        FavouritesStore.shared.toggle(page: pageIndex, of: session)
    }
}
