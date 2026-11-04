# 酷狗媒体源识别配置 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Improve Android car and Bluetooth receivers' recognition of the app as a Kugou-compatible media source while preserving the existing app name and package ID.

**Architecture:** Keep `audio_service` as the exported `MediaBrowserService`, add explicit Kugou-compatible service metadata in the Android manifest, and enrich Dart `MediaItem.extras` with stable source identifiers consumed by native/vehicle integrations. Preserve existing standard and vendor broadcast actions.

**Tech Stack:** Flutter/Dart, `audio_service`, Android Manifest, Kotlin.

## Global Constraints

- Do not change `applicationId` (`com.hoilai.mm.music`) or visible app label (`慧声飞扬`).
- Keep `com.android.music.*` and vendor metadata/play-state broadcasts.
- Do not emit play-state semantics for lyric line updates.

### Task 1: Declare media service identity

**Files:**
- Modify: `android/app/src/main/AndroidManifest.xml`

- [ ] Add stable service metadata under `com.ryanheise.audioservice.AudioService` for a Kugou-compatible source label and media service category, while retaining the existing `MediaBrowserService` intent filter.
- [ ] Run `./gradlew :app:processDebugMainManifest` from `android/` and verify the merged manifest contains the exported audio service and metadata.

### Task 2: Add source metadata to MediaItems

**Files:**
- Modify: `lib/services/music_audio_handler.dart`

- [ ] Add source metadata (`source`, `sourceName`, and a stable provider id) to both normal and lyric-updated `MediaItem.extras` maps.
- [ ] Run `dart format lib/services/music_audio_handler.dart` and `flutter analyze lib/services/music_audio_handler.dart`.

### Task 3: Verify integration

**Files:**
- No additional files.

- [ ] Run `git diff --check`.
- [ ] Run the focused audio and Android configuration checks; report any unavailable Android SDK/build dependency explicitly.
