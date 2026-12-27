import SwiftUI

extension Color {
    init(_ cover: ArtworkColor) {
        self.init(red: cover.red, green: cover.green, blue: cover.blue)
    }
}
