# V22 — distinct streets, character movement, documented centrum facades

This upgrade is confined to the Unreal PC branch and does not change V11 or Android.
The 3,800 × 3,800 m map, existing real-world GRB outlines and DTM/DSM, and surviving
V11 mesh details remain in use. No interiors or storage cap.

* New independent original albedo and normal maps for concrete sidewalk slabs,
  curb stones and parking setts. Existing asphalt, gravel and cobbles remain.
  Geographic road classification replaces the blanket market paving rectangle.
* Six original citizen rigs get a PC-only forward reference bone in the
  self-contained GLB; the runtime reads the imported skeleton rather than
  relying on a fixed yaw. FK measures the stance speed from each clip; runtime
  playback follows actual movement speed with hysteresis and phase preservation.
  A new import folder prevents stale V21 rigs from masquerading as V22.
* GRB address points (494 selected from a 1,824-point centre extraction) link
  23 hand-authored exterior profiles to actual building footprints. See
  Data/Source/centre-facades.json for individual source URLs, and
  centre-addresses.json for attribution and selection metadata. Geometry is
  original; no source photographs were copied. Current shop fit-outs, roof
  details, floor heights and undocumented addresses require contemporary survey.
  Profiles are source-based reconstructions, not modern 1:1 scans.
* Local data checks: 23 documented frontages, 1,696 geometry panels in the
  standalone measured-elevation test; 350 sampled building footprints and
  four vehicle geometries pass the existing geometry test. The six previous
  genuine PC GLBs were used to exercise the FK/marker code: walk 106.24–106.82
  cm/s and run 263.93–264.75 cm/s. Five street maps are pairwise visually distinct
  by pixel difference. Python syntax checks passed.
* CI regenerates data and checks actual rendered frontage counts and materials.
  Windows Unreal 5.9 import, cooking, smoke test and visual/walking playtest
  are not verified locally. Do not equate asset-level checks with runtime QA.
