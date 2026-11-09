import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

@main
struct LiveActivityWidgetBundle: WidgetBundle {
  var body: some Widget {
    NowPlayingLiveActivity()
  }
}

struct NowPlayingLiveActivity: Widget {
  private let lyricsURL = URL(string: "kgkamusic://player/lyrics")!

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: NowPlayingActivityAttributes.self) { context in
      HStack(spacing: 12) {
        CoverArtwork(fileName: context.state.coverFileName, size: 56)
        VStack(alignment: .leading, spacing: 4) {
          Text(context.state.title)
            .font(.headline)
            .lineLimit(1)
          Text(context.state.artist)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
          if !context.state.lyric.isEmpty {
            Text(context.state.lyric)
              .font(.caption)
              .lineLimit(1)
          }
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 14)
      .activityBackgroundTint(.black.opacity(0.88))
      .activitySystemActionForegroundColor(.white)
      .widgetURL(lyricsURL)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          CoverArtwork(fileName: context.state.coverFileName, size: 44)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Image(systemName: "waveform")
            .foregroundStyle(.tint)
        }
        DynamicIslandExpandedRegion(.center) {
          VStack(spacing: 2) {
            Text(context.state.title).font(.headline).lineLimit(1)
            Text(context.state.artist)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        DynamicIslandExpandedRegion(.bottom) {
          if !context.state.lyric.isEmpty {
            Text(context.state.lyric)
              .font(.subheadline)
              .lineLimit(2)
              .multilineTextAlignment(.center)
          }
        }
      } compactLeading: {
        CoverArtwork(fileName: context.state.coverFileName, size: 22)
      } compactTrailing: {
        Image(systemName: "waveform")
          .foregroundStyle(.tint)
      } minimal: {
        CoverArtwork(fileName: context.state.coverFileName, size: 22)
      }
      .widgetURL(lyricsURL)
      .keylineTint(.accentColor)
    }
  }
}

private struct CoverArtwork: View {
  let fileName: String?
  let size: CGFloat

  var body: some View {
    Group {
      if let image = sharedImage {
        Image(uiImage: image)
          .resizable()
          .scaledToFill()
      } else {
        Image(systemName: "music.note")
          .resizable()
          .scaledToFit()
          .padding(size * 0.22)
          .foregroundStyle(.white)
          .background(.tint)
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
  }

  private var sharedImage: UIImage? {
    guard let fileName,
          let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: LiveActivitySharedStorage.appGroup
          ) else { return nil }
    return UIImage(contentsOfFile: container.appendingPathComponent(fileName).path)
  }
}
