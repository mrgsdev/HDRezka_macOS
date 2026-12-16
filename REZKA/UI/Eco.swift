import AppKit
import ImageIO
import SwiftUI

// «Эко», the third design, and «Минимум», the fourth: the first design's layout with everything that
// keeps the CPU and GPU busy for looks taken out, following Apple's energy guidance for Mac apps. Nothing animates, so no frame is
// drawn unless something changed; nothing is blurred, translucent or shadowed, so no offscreen passes;
// loading marks stand still instead of spinning at the display's frame rate; and posters are decoded at
// the size they are shown, not the size they were uploaded.

extension View {
    /// In «Эко» and «Минимум», stops every animation and transition in this view and below, and draws
    /// loading marks that stand still. Put it at the root of each window and sheet.
    @ViewBuilder
    func ecoStill() -> some View {
        if DesignVersion.isStill {
            transaction { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
            .progressViewStyle(StillProgressViewStyle())
        } else {
            self
        }
    }

    /// The system's blue link, or in «Эко» and «Минимум» a link in their graphite accent, so the
    /// palette stays monochrome. For a button or a `Link`.
    @ViewBuilder
    func linkStyleKeepingPalette() -> some View {
        if DesignVersion.isStill {
            buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
        } else {
            buttonStyle(.link)
        }
    }

    /// A shadow, except in «Эко» and «Минимум», where each one is an offscreen pass the GPU is spared.
    @ViewBuilder
    func shadowUnlessEco(color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View {
        if DesignVersion.isStill {
            self
        } else {
            shadow(color: color, radius: radius, x: x, y: y)
        }
    }
}

/// A progress view that doesn't move: an hourglass while waiting, a plain bar for how far along.
/// A spinning indicator redraws at the display's frame rate for as long as it is on screen.
struct StillProgressViewStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        StillProgress(fraction: configuration.fractionCompleted)
    }
}

private struct StillProgress: View {
    let fraction: Double?

    @Environment(\.controlSize) private var controlSize

    var body: some View {
        if let fraction {
            GeometryReader { proxy in
                Capsule()
                    .fill(Brand.panel)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(4, proxy.size.width * min(max(fraction, 0), 1)))
                    }
            }
            .frame(height: 4)
            .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
        } else {
            Image(systemName: "hourglass")
                .font(.system(size: controlSize == .small || controlSize == .mini ? 12 : 20))
                .foregroundStyle(.secondary)
                .accessibilityLabel("Загружается…")
        }
    }
}

/// Decodes a poster straight to the size it is shown at. A full-size decode keeps a buffer the size of
/// the uploaded picture and scales it at every draw; a thumbnail made once off the main thread is a
/// fraction of the memory and costs nothing to draw.
enum PosterDecoder {
    /// Pixels along the longest side: a details page's 360-point poster on a Retina display.
    static let maxPixelSize = 720

    static func downsampled(_ data: Data) async -> NSImage? {
        let image = await Task.detached(priority: .utility) { () -> CGImage? in
            let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
            guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
            let options = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            ] as CFDictionary
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        }.value
        return image.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
    }
}
