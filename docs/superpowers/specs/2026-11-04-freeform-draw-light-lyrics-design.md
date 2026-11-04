# Freeform Draw-Light Lyrics Design

## Goal

Make the full-player lyric page's Draw-Light mode feel like a live lyric stage rather than a conventional scrolling list. The stage may show at most three lyric entries at a time, with deliberately varied placement and scale, plus restrained motion and warm word-level light.

## Scope and behavior

- Apply the new composition to the full-player lyric page when Draw-Light is enabled. Standard lyric mode remains unchanged.
- Keep the existing player timing model and lyric controller as the source of truth. Seeking, scrubbing, pause/resume, track changes, and translation/romanization display choices continue to work.
- Show the active line plus up to one neighboring line before and after it. Near the beginning or end, fill the available slots from the remaining direction; never render more than three entries.
- Give the active line the strongest contrast and scale. Neighboring lines use lower opacity and varied scale, alignment, and small positional offsets. Layout variation is deterministic per lyric index so it does not jump on every frame or rebuild.
- On line changes, animate entries with a short fade and drift/scale transition. The active words retain the existing timing-based warm glow. Keep effects legible and avoid continuous high-cost per-word animation.
- Respect system reduced-motion settings by removing drift and scale movement while retaining a stable, readable layout and lyric timing.
- If lyrics are empty, retain the existing loading/empty states. If only one or two lyric lines are available, show only those lines.
- The compact car sidebar and external/desktop lyric surfaces keep their current layout in this iteration; the reference image is a full-screen stage composition and those surfaces have different space and interaction constraints.

## Implementation shape

Add a focused freeform stage widget for the full-player lyric viewport. It receives the current lyric list, active index/progress, display mode, and playback callbacks; it selects the three-line window and paints a stable asymmetric composition. Reuse existing lyric conversion, timing, blur/glow helpers where practical. Keep the stage transparent so the existing Draw-Light background remains visible.

## Validation

Check the full-player lyric page with one, two, and many lyric lines; verify no more than three entries are visible, line changes animate, word glow follows playback, translation/romanization variants remain readable, and reduced-motion disables movement. Run targeted Flutter analysis and the relevant existing lyric tests.
