import Foundation
import Testing

@testable import MathPDFCore

/// Favourite pages: marked by page ID, so they follow page changes.
struct FavouritePagesTests {
    private let identity = PageIdentity(pageCount: 4)

    @Test func togglingMarksAndUnmarks() {
        var favourites = FavouritePages()
        let page = identity.pageIDs[2]
        favourites.toggle(page, of: identity.documentID)
        #expect(favourites.contains(page, of: identity.documentID))
        #expect(favourites.indices(in: identity) == [2])
        favourites.toggle(page, of: identity.documentID)
        #expect(!favourites.contains(page, of: identity.documentID))
        #expect(favourites == FavouritePages())
    }

    @Test func theyFollowMovedAndDeletedPagesAndComeBackOnUndo() {
        var favourites = FavouritePages()
        for index in [1, 3] {
            favourites.toggle(identity.pageIDs[index], of: identity.documentID)
        }
        let ids = identity.pageIDs
        // the last page moved to the front, then the second one deleted
        let moved = PageIdentity(
            documentID: identity.documentID,
            pageIDs: [ids[3], ids[0], ids[1], ids[2]])
        #expect(favourites.indices(in: moved) == [0, 2])
        let deleted = PageIdentity(
            documentID: identity.documentID,
            pageIDs: [ids[3], ids[0], ids[2]])
        #expect(favourites.indices(in: deleted) == [0])
        #expect(favourites.indices(in: identity) == [1, 3])
    }

    @Test func eachDocumentHasItsOwn() {
        var favourites = FavouritePages()
        let other = PageIdentity(
            documentID: UUID(), pageIDs: identity.pageIDs)
        favourites.toggle(identity.pageIDs[0], of: identity.documentID)
        #expect(favourites.indices(in: identity) == [0])
        #expect(favourites.indices(in: other).isEmpty)
    }

    /// Every window on a PDF gets the same page IDs, and opening it writes
    /// nothing.
    @Test func everyWindowGetsTheSamePageIDs() async {
        let root = makeTemporaryRoot()
        let store = AnnotationStore(rootURL: root)
        let first = await store.pageIdentity(
            documentHash: testHash, pageCount: 3)
        let again = await store.pageIdentity(
            documentHash: testHash, pageCount: 3)
        #expect(again == first)
        #expect(
            !FileManager.default.fileExists(
                atPath: store.folderURL(testHash).path))
    }

    /// Favourites are kept by page ID, so once there is one the IDs must be
    /// the same after a relaunch.
    @Test func keptPageIDsLastAfterARelaunch() async {
        let root = makeTemporaryRoot()
        let store = AnnotationStore(rootURL: root)
        let kept = await store.pageIdentity(
            documentHash: testHash, pageCount: 3)
        await store.keepPageIdentity(kept, documentHash: testHash)
        let relaunched = AnnotationStore(rootURL: root)
        #expect(
            await relaunched.pageIdentity(documentHash: testHash, pageCount: 3)
                == kept)
    }

    /// A data folder with only the page IDs holds no annotations: the PDF
    /// opens as new, not as damaged.
    @Test func storedPageIDsAloneAreAFreshStart() async {
        let store = AnnotationStore(rootURL: makeTemporaryRoot())
        await store.keepPageIdentity(identity, documentHash: testHash)
        guard case .fresh = await store.load(documentHash: testHash) else {
            Issue.record("not a fresh start")
            return
        }
    }

    @Test func aFileThatCantBeUsedIsLeftAlone() async throws {
        let store = AnnotationStore(rootURL: makeTemporaryRoot())
        try await store.savePageIdentity(identity, documentHash: testHash)
        let other = await store.pageIdentity(
            documentHash: testHash, pageCount: 2)
        await store.keepPageIdentity(other, documentHash: testHash)
        #expect(await store.pageIdentity(documentHash: testHash) == identity)

        let damaged = Data("{\"version\": 2".utf8)
        try damaged.write(to: store.pagesURL(testHash))
        await store.keepPageIdentity(identity, documentHash: testHash)
        #expect(try Data(contentsOf: store.pagesURL(testHash)) == damaged)
    }

    @Test func whatsWrittenIsReadBack() throws {
        let root = makeTemporaryRoot().appending(path: "not yet there")
        let file = FavouritePagesFile(rootURL: root)
        #expect(try file.read() == FavouritePages())
        var favourites = FavouritePages()
        favourites.toggle(identity.pageIDs[1], of: identity.documentID)
        try file.write(favourites)
        #expect(try file.read() == favourites)
    }

    /// Reading it as empty would let the next change overwrite it.
    @Test func aFileThatCantBeReadIsAnError() throws {
        let file = FavouritePagesFile(rootURL: makeTemporaryRoot())
        let damaged = Data("{\"pages\": [".utf8)
        try damaged.write(to: file.url)
        #expect(throws: (any Error).self) { try file.read() }
        #expect(try Data(contentsOf: file.url) == damaged)
    }
}
