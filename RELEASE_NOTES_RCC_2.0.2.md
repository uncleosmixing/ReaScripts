# RCC 2.0.2 — stability and startup hotfix

Thank you for your patience. This update includes the 2.0.1 UI stability fixes and a follow-up for Monitoring FX readiness on startup.

- Fix ReaImGui cursor boundary errors when starting RCC or collapsing Monitor controls.
- Fix the analyzer child lifecycle when completely clipped, preserving the style stack.
- Respect saved and docked window dimensions; synchronize panel layout with Monitor animation. The reported Linux flicker still needs testing.
- Install / Run Analyzer Tap can now wait up to five seconds for REAPER to make the Monitoring FX chain available, without repeatedly resetting FX or clearing meter memory. It stops retrying after the deadline and reports an error if the chain remains unavailable. Never falls back to the ordinary master FX chain.

Monitoring DSP, JSFX DSP bodies, gain, headroom, headphone correction and browser behavior are unchanged.

## Verification
Windows REAPER 7.84 and 7.86 native isolated ReaImGui GUI tests: 180 frames each; clipped analyzer children and collapse/expand tested. REAPER 7.86 Dummy Audio: first-install and existing-tap readiness retry passed with zero physical inputs, stopped transport, no normal master FX, no repeated reset; permanent simulated insertion failure stopped after five seconds. The owner also confirmed analyzer activation on their actual REAPER 7.86 system after applying the corrected files. Linux remains untested.

Install/update through ReaPack using the existing repository. If the analyzer is inactive, wait for REAPER's audio device to initialize, then click Install / Run Analyzer Tap once and allow the retry to complete.
