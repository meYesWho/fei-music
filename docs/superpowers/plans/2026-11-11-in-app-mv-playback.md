# In-app MV Playback Implementation Plan

**Goal:** Play MV inside the application from every existing MV entry.
**Architecture:** Resolve URLs in the existing shared helper, then push MvPlayerPage through the caller's root Navigator. The page owns one video_player controller and its lifecycle. Targets Android and iOS phones and tablets.
**Tech Stack:** Flutter, video_player.

## Constraints
Preserve existing uncommitted player/release changes. No browser fallback. Pause music only after URL resolution. Do not resume music on exit. Restore orientation after fullscreen and dispose video on exit.

## Task 1: shared navigation and playback page
- [x] Add widget regression tests in test/mv_playback_test.dart using a fake VideoPlayerPlatform: open from a real Navigator, assert video view, pause callback, player controls, seek, lifecycle pause, disposal, error retry and fullscreen back.
- [x] Run `flutter test test/mv_playback_test.dart --reporter expanded` and confirm old external-launch behavior fails.
- [x] Create lib/ui/pages/mv_player_page.dart with typed MusicVideo/Uri inputs, loading/error/retry, video aspect ratio, progress Slider, pause/replay, responsive fullscreen, lifecycle pause and safe disposal.
- [x] Modify lib/ui/widgets/mv_playback.dart to accept BuildContext and push MvPlayerPage after resolving URL and pausing music, with mounted checks at async boundaries and a short navigation-only duplicate guard.
- [x] Pass context from lib/ui/pages/home_page.dart, lib/ui/pages/mv_page.dart and lib/ui/widgets/song_action_sheets.dart.
- [x] Verify tests, existing MV service/menu tests, static analysis and Android debug build. Review diff for unrelated edits.

Android uses the existing kugouCompat flavor: `flutter build apk --debug --flavor kugouCompat --target-platform android-arm64`. iOS includes an AVPlayer media-only ATS exception because the URL service accepts HTTP CDN media.
