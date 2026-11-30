import ActivityKit
import Flutter
import UIKit

final class LiveActivityBridge {
  static let shared = LiveActivityBridge()

  private var channel: FlutterMethodChannel?
  private var pendingLyricsLink = false

  private init() {}

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "kgka_music_hl/live_activity",
      binaryMessenger: messenger
    )
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "startOrUpdate":
        guard let arguments = call.arguments as? [String: Any] else {
          result(FlutterError(code: "invalid_arguments", message: "Missing song metadata", details: nil))
          return
        }
        self.startOrUpdate(arguments)
        result(nil)
      case "end":
        self.end()
        result(nil)
      case "consumePendingLyricsLink":
        let pending = self.pendingLyricsLink
        self.pendingLyricsLink = false
        result(pending)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  @discardableResult
  func handle(url: URL) -> Bool {
    guard url.scheme == "kgkamusic",
          url.host == "player",
          url.path == "/lyrics" else {
      return false
    }
    pendingLyricsLink = true
    channel?.invokeMethod("openLyrics", arguments: nil) { [weak self] response in
      if response as? Bool == true {
        self?.pendingLyricsLink = false
      }
    }
    return true
  }

  private func startOrUpdate(_ arguments: [String: Any]) {
    guard #available(iOS 16.1, *) else { return }
    let title = arguments["title"] as? String ?? ""
    let artist = arguments["artist"] as? String ?? ""
    let lyric = arguments["lyric"] as? String ?? ""
    let artworkURL = (arguments["artworkUrl"] as? String).flatMap(URL.init(string:))
    Task {
      await LiveActivityManager.shared.startOrUpdate(
        title: title,
        artist: artist,
        lyric: lyric,
        artworkURL: artworkURL
      )
    }
  }

  private func end() {
    guard #available(iOS 16.1, *) else { return }
    Task { await LiveActivityManager.shared.end() }
  }
}

@available(iOS 16.1, *)
private actor LiveActivityManager {
  static let shared = LiveActivityManager()

  private var activity: Activity<NowPlayingActivityAttributes>?
  private var artworkURL: URL?
  private var artworkFileName: String?
  private var artworkTask: Task<Void, Never>?
  private var artworkRevision = 0
  private var latestState: NowPlayingActivityAttributes.ContentState?
  private var generation = 0
  private var endingActivityGenerations: [String: Int] = [:]

  func startOrUpdate(
    title: String,
    artist: String,
    lyric: String,
    artworkURL: URL?
  ) async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    generation += 1
    let requestGeneration = generation
    if let currentActivity = activity,
       endingActivityGenerations[currentActivity.id] != nil {
      activity = nil
    }
    activity = activity ?? Activity<NowPlayingActivityAttributes>.activities.first {
      endingActivityGenerations[$0.id] == nil
    }

    prepareArtwork(for: artworkURL)

    let state = NowPlayingActivityAttributes.ContentState(
      title: title,
      artist: artist,
      lyric: lyric,
      coverFileName: artworkFileName
    )
    latestState = state
    await publish(state, generation: requestGeneration)
  }

  private func prepareArtwork(for url: URL?) {
    let cachedFileMissing = artworkFileName.map { !coverFileExists(fileName: $0) } ?? false
    guard artworkURL != url || cachedFileMissing else { return }
    artworkTask?.cancel()
    artworkTask = nil
    artworkRevision += 1
    let revision = artworkRevision
    artworkURL = url
    artworkFileName = nil

    guard let url else { return }
    artworkTask = Task {
      let data = await downloadArtwork(from: url)
      guard !Task.isCancelled, artworkRevision == revision else { return }
      artworkTask = nil
      guard let data, let latestState else { return }
      guard let fileName = writeArtwork(data, generation: generation) else { return }
      artworkFileName = fileName
      let state = NowPlayingActivityAttributes.ContentState(
        title: latestState.title,
        artist: latestState.artist,
        lyric: latestState.lyric,
        coverFileName: fileName
      )
      self.latestState = state
      generation += 1
      await publish(state, generation: generation)
    }
  }

  private func publish(
    _ state: NowPlayingActivityAttributes.ContentState,
    generation requestGeneration: Int
  ) async {
    if let activity {
      await activity.update(using: state)
      guard requestGeneration == generation else { return }
      removeCachedArtwork(except: state.coverFileName)
      return
    }
    do {
      activity = try Activity.request(
        attributes: NowPlayingActivityAttributes(),
        contentState: state,
        pushType: nil
      )
      removeCachedArtwork(except: state.coverFileName)
    } catch {
      NSLog("Unable to start Live Activity: %@", error.localizedDescription)
    }
  }

  func end() async {
    generation += 1
    let endGeneration = generation
    prepareArtwork(for: nil)
    latestState = nil
    let activities = Activity<NowPlayingActivityAttributes>.activities
    for endingActivity in activities {
      endingActivityGenerations[endingActivity.id] = endGeneration
    }
    for endingActivity in activities {
      await endingActivity.end(using: nil, dismissalPolicy: .immediate)
    }
    for endingActivity in activities
    where endingActivityGenerations[endingActivity.id] == endGeneration {
      endingActivityGenerations.removeValue(forKey: endingActivity.id)
    }
    guard endGeneration == generation else { return }
    activity = nil
    removeCachedArtwork()
  }

  private func coverFileExists(fileName: String) -> Bool {
    guard let container = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: LiveActivitySharedStorage.appGroup
    ) else { return false }
    return FileManager.default.fileExists(
      atPath: container.appendingPathComponent(fileName).path
    )
  }

  private func downloadArtwork(from url: URL) async -> Data? {
    do {
      let (data, response) = try await URLSession.shared.data(from: url)
      guard (response as? HTTPURLResponse)?.statusCode == 200,
            let image = UIImage(data: data),
            let resized = image.resizedForLiveActivity(maxDimension: 180),
            let encoded = resized.jpegData(compressionQuality: 0.82) else {
        return nil
      }
      return encoded
    } catch {
      NSLog("Unable to download Live Activity artwork: %@", error.localizedDescription)
      return nil
    }
  }

  private func writeArtwork(_ data: Data, generation: Int) -> String? {
    guard let container = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: LiveActivitySharedStorage.appGroup
    ) else { return nil }
    let fileName = "\(LiveActivitySharedStorage.coverFilePrefix)\(generation).jpg"
    do {
      try data.write(
        to: container.appendingPathComponent(fileName),
        options: .atomic
      )
      return fileName
    } catch {
      NSLog("Unable to cache Live Activity artwork: %@", error.localizedDescription)
      return nil
    }
  }

  private func removeCachedArtwork(except retainedFileName: String? = nil) {
    guard let container = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: LiveActivitySharedStorage.appGroup
    ), let files = try? FileManager.default.contentsOfDirectory(
      at: container,
      includingPropertiesForKeys: nil
    ) else { return }
    for file in files where
      file.lastPathComponent.hasPrefix(LiveActivitySharedStorage.coverFilePrefix) &&
      file.lastPathComponent != retainedFileName {
      try? FileManager.default.removeItem(at: file)
    }
  }
}

private extension UIImage {
  func resizedForLiveActivity(maxDimension: CGFloat) -> UIImage? {
    let longest = max(size.width, size.height)
    guard longest > 0 else { return nil }
    let scale = min(1, maxDimension / longest)
    let target = CGSize(width: size.width * scale, height: size.height * scale)
    let renderer = UIGraphicsImageRenderer(size: target)
    return renderer.image { _ in draw(in: CGRect(origin: .zero, size: target)) }
  }
}
