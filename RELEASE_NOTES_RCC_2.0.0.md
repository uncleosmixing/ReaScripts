# RCC 2.0.0

## New workspaces

- **Sample Browser:** local folder navigation, search, single-click audition,
  keyboard browsing with optional autoplay, waveform seeking, loop, tempo sync,
  half/double-speed toggles, insertion and arrangement drag-and-drop.
- **FX Browser:** installed effects grouped by manufacturer, search, user-created
  screenshot cards, single-click capture of an already open plugin, insertion
  with automatic GUI opening, and drag-and-drop onto a destination track.

## Metering and reference comparison

- Independent MIX/REF spectrum overlays, difference view and HOLD.
- Visual spectrum matching without changing audio.
- Paired sample Peak, RMS, LUFS M/S/I and difference readouts.
- Integrated loudness accumulation and reset for both sources.
- Compact and full-size guitar tuner, tuning presets and A4 calibration.
- Updated waveform rendering and reduced visual flicker.
- Direct reference-slot file drops without mandatory copying.
- Project-linked loop handling, file-location menu and MIX startup selection.

## Headphone correction

- AutoEq profile search by manufacturer, series/prefix and model.
- Profile download/application, measured response, EQ and calculated after-EQ curves.
- Cached artwork and product links where available.
- Corrected imported shelving-filter Q handling.

## Startup and interface

- Built-in startup setting under the RCC title's context menu.
- Duplicate-instance protection, Reference Player initialization retries,
  and toolbar close/reopen behavior.
- REAPER CPU indicator, global tooltip toggle, vector tab icons and refined layout.
- Analyzer and interface performance improvements.

## Installation

Import https://raw.githubusercontent.com/uncleosmixing/ReaScripts/main/index.xml
into ReaPack. Existing users: **Extensions > ReaPack > Synchronize packages**.
Restart RCC after updating.

Requires REAPER 7 and ReaImGui. Sample preview requires SWS.
Plugin screenshot capture additionally requires js_ReaScriptAPI.
Disable any old SWS startup entry for RCC when enabling native startup.

The included PDF manuals cover the earlier release. Sample and FX browsers are
first versions. Headphone artwork/product-link availability varies by model.

Roof|control: Ilya-audio / Ilya Kuznetsov (MIT).
AutoEq: Jaakko Pasanen and contributors.
