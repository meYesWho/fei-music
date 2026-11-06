# Stable Stage Lyric Effects Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Keep the stage lyric style while removing the animation and paint workload that can freeze the Android app.

**Architecture:** Keep `FreeformLyricStage` as the synchronized four-line renderer and `FreeformLyricStageBackground` as the single background animation. Replace per-slot perpetual motion and per-glyph trail painters with one-shot entrance animation, lightweight transforms, and bounded background primitives. Existing player settings and standard lyric rendering remain unchanged.

**Tech Stack:** Flutter/Dart, `flutter_test`, CustomPainter, AnimationController.

## Global Constraints

- Preserve stage layout, lyric timing, seek taps, translations, and persisted style selection.
- Keep background animation stopped when paused, scrubbing, hidden, ticker-disabled, or reduced-motion.
- Use fixed upper bounds for background draw operations.
- Add a regression test before production changes and observe it fail.

---

### Task 1: Add the stability regression test

**Files:**
- Modify: `test/freeform_lyric_stage_test.dart`

- [ ] Replace the test named `active glyphs keep flowing independently after entrance` with `stage lyrics stop scheduling frames after entrance`.
- Render one playing line, pump past the 720 ms entrance, assert the glyph remains present, pump one second, and assert `tester.binding.hasScheduledFrame` is false. Keep the cleanup and controller disposal from the original test.
- Run `flutter test --no-pub test/freeform_lyric_stage_test.dart --reporter expanded` and confirm this test fails because the current `_flow` animation keeps scheduling frames.

### Task 2: Remove perpetual per-slot and per-glyph work

**Files:**
- Modify: `lib/ui/widgets/freeform_lyric_stage.dart` (`_StageLyricSlotState`, `_KineticGlyphLine`, trailing painter)

- [ ] Remove `_flow`, `motion`, `_glyphOrbit`, and `_GlyphTrailPainter`.
- [ ] Keep `_entrance` and `_reveal`; make `_syncEntrance` only start the one-shot entrance or set it complete for reduced motion, and dispose only those two animation objects.
- [ ] Make `_KineticGlyphLine` listen only to `_entrance`; place glyphs with deterministic small offsets, use at most one low-radius shadow for started/sung glyphs, and retain `_glyphHasStarted`/`_glyphIsSung` color behavior.
- [ ] Remove the `AnimatedBuilder` wrapper for inactive slots and render their `RichText` directly, so inactive lines repaint only when lyric progress or layout changes.
- [ ] Run the regression test and the full `test/freeform_lyric_stage_test.dart`; both must pass.

### Task 3: Bound and simplify the background painter

**Files:**
- Modify: `lib/ui/widgets/freeform_lyric_stage.dart` (`FreeformLyricAtmospherePainter`)
- Test: `test/freeform_lyric_stage_test.dart`

- [ ] Keep the base radial gradient and moving source, but reduce rays to four, remove their mask filters and additive blend mode, and use low-alpha gradients.
- [ ] Cap particles at 48 with a fixed deterministic seed, draw one small circle per particle, and retain the warm source glow without a full-width flare blur.
- [ ] Preserve `shouldRepaint` phase behavior and the existing reduced-motion freeze test.
- [ ] Run `flutter test --no-pub test/freeform_lyric_stage_test.dart test/draw_light_lyrics_test.dart --reporter expanded`.

### Task 4: Verify the complete change

**Files:**
- Review: `lib/ui/widgets/freeform_lyric_stage.dart`, `test/freeform_lyric_stage_test.dart`

- [ ] Run `flutter analyze lib/ui/widgets/freeform_lyric_stage.dart test/freeform_lyric_stage_test.dart test/draw_light_lyrics_test.dart`.
- [ ] Run `git diff --check` and inspect `git status --short` to confirm only the intended source/test/spec/plan files changed alongside pre-existing distribution artifacts.
- [ ] Run the focused tests again after analysis and report exact results; do not claim Android runtime stability without a device run.
