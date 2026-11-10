# 首页卡片比例与留白 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Make homepage radio cards square, enlarge master-quality song covers and discovery artwork, and restore comfortable spacing.

**Architecture:** Keep the existing homepage widget tree and data flow. Adjust dimensions in `home_page.dart`, then extend the existing widget test to assert the resulting geometry and scroll reachability at normal and large text scales.

**Tech Stack:** Flutter, Dart, flutter_test.

## Global Constraints

- Keep精选 MV above推荐歌单.
- Preserve radio playback, pagination, and existing content behavior.
- Keep layout responsive at 320/375 logical pixel widths and 1.8x text scaling.
- Do not add dependencies.

---

### Task 1: Restore homepage card proportions and spacing

**Files:**
- Modify: `test/home_compact_content_test.dart`
- Modify: `lib/ui/pages/home_page.dart`
- Modify: `lib/ui/widgets/home_mv_section.dart`

**Interfaces:**
- Consumes the existing `HomePage`, `HomeMvSection`, `AppHorizontalRail`, and widget-test fakes.
- Produces visible square radio cards, 48px master-quality artwork, 88px discovery covers, and less compressed section spacing without changing callbacks or services.

- [x] **Step 1: Add geometry assertions**

Extend the existing homepage test by finding the radio card and artwork widgets and inspecting their render sizes. Assert radio card width and height are within one logical pixel, master artwork is 48x48, and representative horizontal artwork is 88x88. Retain the test's existing song paging and playlist reachability assertions.

- [x] **Step 2: Run the focused tests and verify failure**

Run: `flutter test test/home_compact_content_test.dart`
Expected: the new size assertions fail against the current 88-100px radio-card cap and 36/76px artwork.

- [x] **Step 3: Apply the smallest layout changes**

In `home_page.dart`, set the phone radio-card height to the measured half-width tile size, keeping the two tiles square across available widths; increase master song artwork and row height to 48 and 60 respectively; increase horizontal discovery artwork widths and image sizes to 88; increase separator and section/header gaps from 8 to 10-12 where these rails are defined. In `home_mv_section.dart`, increase MV thumbnail width from 128 to 144, preserve its 16:9 ratio, and increase rail/header gaps to match the other discovery rails.

- [x] **Step 4: Run focused tests and formatting**

Run: `dart format lib/ui/pages/home_page.dart lib/ui/widgets/home_mv_section.dart test/home_compact_content_test.dart`
Run: `flutter test test/home_compact_content_test.dart test/home_mv_section_test.dart test/mv_featured_test.dart`
Expected: all focused tests pass with no layout exceptions at 375px and 1.8x text scale.

- [x] **Step 5: Run analysis and inspect the final diff**

Run: `dart analyze lib/ui/pages/home_page.dart lib/ui/widgets/home_mv_section.dart test/home_compact_content_test.dart`
Run: `git diff --check`
Expected: no new analyzer findings and no whitespace errors. Review the diff to confirm MV remains above playlists and no data or playback behavior changed.


## Additional approved adjustment

Latest user correction: prioritize page-wide balance. Use 44px lightweight inline tabs with 14px labels and 16px icons; remove prominent borders and filled unselected blocks. Use onSurfaceVariant for readable unselected labels, a subtle primary tint for the selected tab, and horizontal scrolling when measured labels need it. Cap both square radio cards at 132px and center the pair. Cover light/dark themes and 1.8x/2.5x text.

## Verification

- Red phase reproduced non-square radio cards and undersized MV artwork; new tab assertions also failed before implementation.
- Focused tests cover square radio cards, 48px master covers, 88px discovery covers, 144x81 MV thumbnails, song paging, playlist reachability and complete tab labels.
- Rendered Chinese-font light/dark previews at 375px and a large-text 320px preview. The large-text preview exposed clipped navigation labels; the tab row now measures label width and allows scrolling when needed.
- Temporary screenshot tests were removed after inspection.

- Final verification: 348 Flutter tests passed; targeted Dart analysis found no issues; git diff --check passed. Chinese-font final previews were inspected in light/dark themes and large text.
