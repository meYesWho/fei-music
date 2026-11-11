# Lyric Bottom Layout

**Goal:** Apply the approved three-row lyric footer without time labels.
**Scope:** lib/ui/pages/player_page.dart only; preserve existing MV playback and other local edits.

- Move MV/comment actions from the progress trailing slot into a centered auxiliary row below transport controls; keep conditional MV visibility and callbacks.
- Keep progress full-width with showTime false; center transport, bring skip buttons nearer play, and mute outer controls on portrait phones.
- Replace the elongated active page marker with two subtle round dots; retain existing lyric fade and compact/watch behavior.
- Verify existing lyric renderer/MV entry tests, landscape layout tests and targeted static analysis. This reversible visual change needs no new implementation-mirroring tests.
