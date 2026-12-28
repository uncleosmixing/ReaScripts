# Room Control Center

Dockable monitoring, metering, reference playback and headphone correction control center for REAPER.

## RCC 2.0.2 — stability hotfix

Fixes ReaImGui startup/collapsed Monitor errors, clipped analyzer child lifecycle, saved window geometry and delayed Monitoring FX readiness on startup. Validated in REAPER 7.84/7.86 on Windows; Linux feedback welcome. DSP and monitoring gain unchanged. [Release notes](RELEASE_NOTES_RCC_2.0.2.md).

## RCC 2.0.0

Three workspaces in one dockable panel: **Metering**, **Sample Browser** and **FX Browser**.

- MIX/REF spectrum overlay, difference view, visual matching and paired loudness measurements.
- Integrated AutoEq headphone profile browser with response curves and optional artwork.
- Guitar tuner with compact header and full-size views.
- Sample auditioning, waveform seeking, tempo sync, speed toggles and project drag-and-drop.
- Manufacturer-based FX browser, one-click plugin screenshots and track drag-and-drop.
- Native startup option, toolbar toggle, optional tooltips and optimized waveform rendering.

See [release notes](RELEASE_NOTES_RCC_2.0.0.md).

![Metering](screenshots/rcc_2_0_metering.png)
![Sample Browser](screenshots/rcc_2_0_sample_browser.png)
![FX Browser](screenshots/rcc_2_0_fx_browser.png)

## Installation

1. Install [ReaPack](https://reapack.com/) and **ReaImGui**.
2. In REAPER: `Extensions > ReaPack > Import repositories`.
3. Add: `https://raw.githubusercontent.com/uncleosmixing/ReaScripts/main/index.xml`
4. Synchronize packages.
5. Install **Room Control Center**.
6. Restart REAPER.

## Features

- Monitor Control (A/B/C switching, dim, mono)
- Level Metering (BS.1770/EBU R128)
- Spectrum Analyzer
- Waveform Display
- Spatial Panel
- Headphone Calibration
- Reference Player
- Dockable Interface

## Dependencies

- REAPER 7
- ReaPack
- ReaImGui
- SWS for sample preview playback
- js_ReaScriptAPI for plugin screenshot capture

For existing installations, run **Extensions > ReaPack > Synchronize packages**,
then restart RCC. Enable startup through the right-click menu on the RCC title.
Disable an old SWS startup entry for RCC if you use the built-in startup option.
The included PDF manuals cover the earlier version and do not yet describe every 2.0 feature.

## Bundled Third-Party

Roof|control by Ilya-audio / Ilya Kuznetsov (MIT License) - headphone monitoring with speaker emulation and crossfeed.

- GitHub: https://github.com/Ilya-audio/roof_control
- Releases: https://github.com/Ilya-audio/roof_control/releases
- Video demo: https://www.youtube.com/watch?v=u_sbqv-6IHA
- Support / Boosty: https://boosty.to/rooftopstudio
- AutoEq profiles: https://autoeq.app
