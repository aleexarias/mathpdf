import SwiftUI

/// The bookmark over the top right of the page: filled when the page on
/// screen is a favourite, and a click marks or unmarks it.
struct FavouriteButton: View {
    let viewer: Viewer

    var body: some View {
        if viewer.canMarkFavourites {
            let isFavourite = viewer.isFavourite
            let title =
                isFavourite ? "Remove from Favourites" : "Add to Favourites"
            Button(action: viewer.toggleFavourite) {
                Image(systemName: isFavourite ? "bookmark.fill" : "bookmark")
                    .imageScale(.large)
                    .foregroundStyle(
                        isFavourite ? Color.accentColor : .primary
                    )
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .floatingOverPage(Circle())
            .help(title)
            .accessibilityLabel(title)
            .padding([.vertical, .trailing], 10)
        }
    }
}
