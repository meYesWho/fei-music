import ActivityKit
import Foundation

@available(iOS 16.1, *)
struct NowPlayingActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    let title: String
    let artist: String
    let lyric: String
    let coverFileName: String?
  }
}

enum LiveActivitySharedStorage {
  static let appGroup = "group.com.example.kgkaMusicHl.liveactivity"
  static let coverFilePrefix = "now-playing-cover-"
}
