# RCC 2.0.1 — stability update

- Fix startup and collapsed Monitor layout cursor extents in ReaImGui.
- Fix clipped analyzer child lifecycle and style-stack balance.
- Honor saved and docked window geometry instead of forcing window dimensions on every frame; use a consistent animation height. This may help the reported Linux full-height flicker; Linux confirmation is still pending.

No changes to monitoring DSP, gain, headroom, headphone correction, or browser features.

## Verification
Exact staged release: 93 indexed files verified. Twelve offline regressions passed in prior candidate validation, including Lua syntax and UI lifecycle checks. Fresh isolated REAPER 7.84/x64 + ReaImGui / Dummy Audio test: 180 real GUI frames, 131 clipped Child scenarios, two Monitor toggles, no UI errors. No physical input/output, recording, or transport used; plugin load attempts blocked. Linux has not been tested.

Thanks to everyone who reported these issues, and apologies for the delay.
