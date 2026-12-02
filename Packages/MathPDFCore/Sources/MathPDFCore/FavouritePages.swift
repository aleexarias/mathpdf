import Foundation

/// Pages marked as favourites, by document and page ID (see `PageIdentity`):
/// a favourite stays with its page when pages move, goes when the page is
/// deleted, and comes back if that's undone. Kept apart from the annotations:
/// favourites aren't versioned or exported.
public struct FavouritePages: Codable, Equatable, Sendable {
    /// Page IDs by document ID.
    private var pages: [String: Set<UUID>] = [:]

    public init() {}

    public func contains(_ page: UUID, of document: UUID) -> Bool {
        pages[document.uuidString]?.contains(page) == true
    }

    public mutating func toggle(_ page: UUID, of document: UUID) {
        let key = document.uuidString
        if pages[key]?.remove(page) == nil {
            pages[key, default: []].insert(page)
        }
        if pages[key]?.isEmpty == true { pages[key] = nil }
    }

    /// The indices of the favourite pages of `identity`, in page order.
    public func indices(in identity: PageIdentity) -> [Int] {
        guard let favourites = pages[identity.documentID.uuidString] else {
            return []
        }
        return identity.pageIDs.indices.filter {
            favourites.contains(identity.pageIDs[$0])
        }
    }
}

/// `favourite-pages.json` in the data folder.
public struct FavouritePagesFile: Sendable {
    public let url: URL

    public init(rootURL: URL) {
        url = rootURL.appending(path: "favourite-pages.json")
    }

    /// Empty if there's no file yet. Throws if there is one that can't be
    /// read, which must then not be overwritten.
    public func read() throws -> FavouritePages {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return FavouritePages()
        }
        return try JSONDecoder().decode(
            FavouritePages.self, from: Data(contentsOf: url))
    }

    public func write(_ favourites: FavouritePages) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try AtomicFile.write(encoder.encode(favourites), to: url)
    }
}
