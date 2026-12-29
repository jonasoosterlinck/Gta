# V9 QA – reproduction and repair

Local engine: Godot 4.8 headless. V8 Godot Physics; V9 Jolt Physics. Fixed 60Hz, deterministic route sampling (seed 20261229); 1,000 actual character movement scenarios, 73 locations, 48,053 simulated physics frames per suite. Repeatable short runs start at street anchors with independently chosen capsule-clear directions and 47 movement frames per case. Nearby NPCs enabled in 100 scenarios. This is not a full manual playthrough, exact street-by-street end-to-end route proving, FPS measurement, or Android device test.

| Diagnostic | V8 | V9 local |
|---|---:|---:|
| Affected scenarios | 214 | 0 |
| Player command retained after pause | 200 | 0 |
| Submenu retained after map navigation | 200 | 0 |
| Vehicle input retained after pause | 50 | 0 |
| Residual lateral velocity after vehicle exit | 50 | 0 |
| Unexpected short movement, Peperstraat and Zwarte Zustersstraat | 18 | 0 |
| Movement distance | 1143.2 m | 1156.2 m |

Repairs: clear action and movement input on pause, map, vehicle transitions and focus loss; retain map return context; stop vehicle velocity/side-slip; Jolt collision handling, smaller collision margin, swept 17cm step checks; safe street relocation and exit capsule validation including dynamic pedestrians and traffic; second camera occlusion ray after smoothing; validated and atomic progress/settings saves, V8 migration (legacy energy/fuel/interior state ignored); repair asynchronous texture quality race and prevent road wetness affecting dry facade materials; suspend hidden pedestrian animations and reduce unused colliders. Remove building interiors, energy and fuel entirely. Keep vehicle entry and condition. The 1.22GB high-resolution data remains in the full APK; optional compact QA edition recompacts textures only.

Additional local regression passed: building interiors absent; counters absent; menu hierarchy and touch release; V8 save migration, malformed save rejection and occupied location fallback. Existing full smoke integration passed (73 public anchors, 4 heritage buildings, geographic collisions, 309 source maps, 48 vehicles, 126 NPCs, weather, controls). Android CI runs the same 1,000-case suite and smoke test on pinned Godot 4.4.1.
