import SwiftUI

extension MediaKind {
    /// For the label in a poster's corner, as the site draws it.
    var symbol: String {
        switch self {
        case .film: "video.fill"
        case .series: "tv.fill"
        case .cartoon: "sparkles.tv.fill"
        case .anime: "wand.and.stars"
        case .show: "theatermasks.fill"
        case .unknown: "questionmark"
        }
    }
}

/// «Фильм», «Сериал»… in a poster's top corner, as on the site.
struct KindBadge: View {
    let kind: MediaKind

    var body: some View {
        if let title = kind.title {
            HStack(spacing: 4) {
                Text(title)
                Image(systemName: kind.symbol)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.accentColor, in: UnevenRoundedRectangle(bottomLeadingRadius: 8))
        }
    }
}
