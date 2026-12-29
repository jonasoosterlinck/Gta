# Aalst District: separate UE 5.5 PC prototype (V12–V16 workstream)

This folder is additive. Godot V11 and Android sources, workflows and settings are unchanged. This is **not a released Windows build**. The C++ gameplay prototype and editor bootstrap require actual Unreal Engine 5.5 testing. No building interiors, energy, fuel, or hard game storage limit.

## Reproduce the measured world

Run from the repository root with Python 3.12:

```sh
python -m pip install -r unreal/Tools/requirements.txt
python unreal/Tools/fetch_geo.py
python unreal/Tools/compile_world.py
python unreal/Tools/make_car.py
python unreal/Tools/validate.py
python unreal/Tools/audit_expansion.py
python unreal/Tools/preview_world.py
```

Source download: GRB WFS (GBG, WBN, Wegsegment, WTZ, SBN, WPI) and DHMV II DTM WCS (real 1 m pixels, 2013–2015). 16 WCS tiles mosaicked at native resolution. Source files aren't duplicated in Git; the world-data CI job regenerates them and publishes source and generated data artifacts. Download both artifacts if making a reproducible snapshot. Never silently substitute missing LiDAR data. Original V11 park interpretation and market style/address references are read from `assets/pc_source`.

World: EPSG:31370, bounding box (125040,179100,128840,182900), 3,800 × 3,800 m. UE X east, UE Y south, cm; origin E126940 / N181000. Elevations of DHMV II are TAW metres, stored as UE cm. Native 1 m DTM is kept; runtime terrain triangles use a 5 m grid, including continuous tile borders. Roads follow terrain interpolation and are clipped to measured road polygons; water crossings are cut unless a simple bank-to-bank deck estimate passes conservative geometric tests. Remaining crossing IDs and steep profiles are flagged, **not fixed by claiming road continuity**. Tunnels, stairs, actual curb and bump dimensions, water levels, bridge deck heights, surface texture classes and current building heights need separate surveys. GRB road hardness is interpreted; central cobblestone area and park paths are approximate. Individual market profiles are linked by V11 geocoded addresses, not measured 3D façade scans. Roofs, windows, trees and facades are modeled estimates. Terrain outside water/main roads is grass-colored proxy geometry, not a land-use survey.

## Run on a Windows machine with UE 5.5 and Visual Studio C++ toolchain

Generate the world first (or download the Actions artifact into `unreal/Content/WorldData`). Open the project as a C++ project, or run:

```powershell
./unreal/Tools/build_windows.ps1 -UE "C:/Program Files/Epic Games/UE_5.5"
```

The script compiles Editor, generates a minimal map and material through the Unreal Python plugin, then cooks/builds/packages with RunUAT. It fails on missing data, failed editor build or missing .exe. No Windows runner with UE is assumed. The build remains unverified until this procedure succeeds. Do not treat the Linux geometry workflow as a Windows build.

Prototype controls: WASD, mouse, Shift sprint, Space jump/brake, E enter/exit nearby single test vehicle, C camera, F5 quality, F6 dry/wet lighting and grip, F7 time. Controller walking axes are mapped. Source-level HUD reads the measured centerline graph for a nearby minimap, road-name approximation and speed readout. Vehicle spring contact, lateral grip and brake forces are source-level prototypes, not validated Chaos Vehicles. The car body is an original modeled exterior (no protected game assets); the displayed humanoid is intentionally a primitive gait proxy, not a realistic finished rig. No NPC traffic or actual rain, street lights, audio, photo mode, vehicle damage, parking, GPS route UI or save game yet. Realistic humanoids require importing the existing CC0 source rig/animation and verifying retargeting/IK in UE. World tiles stream in a local radius using ProceduralMeshComponent instead of claiming World Partition/Nanite on runtime meshes; Lumen and virtual shadow settings are configured, not performance-tested.

## Verification levels
- Geometry: source bounds/CRS/resolution/no-data checks, finite vertices, index range, per-tile heights, seams, 1,000 deterministic route graph probes on largest connected component (not game walks).
- Unreal: compile, cook, open and use deck/curb/grass/road tests on Windows, vehicle control, collision, walking & camera, performance profiling — pending.
- Sources: Digitaal Vlaanderen GRB (https://geo.api.vlaanderen.be/GRB/wfs) and DHMV II (https://download.vlaanderen.be/product/939-digitaal-hoogtemodel-vlaanderen-ii-dtm-raster-1-m), open-data attribution preserved. See original `docs/credits.md` for V11 park and market source attribution. No imagery from Google or another game distributed.

## Acceptance checklist
V12: verified world geometry and real height map; verify engine import and bridge fixes.
V13: expand individual architectural references, material textures, actual surface and park surveys.
V14: retarget CC0 rig, anim graph, foot IK and proper Chaos vehicle bodies; test suspension and obstacles.
V15: proper NPC traffic following lanes with priority, signals, cyclists, pedestrians, daylight and sound.
V16: accessibility/settings UI, streaming profiling, launchable Windows build and in-engine regression tests.

### Character migration
Independent CI job `cc0_people` regenerates the six original V11 male/female MakeHuman-based rigs and eight original animation clips, embeds texture files in each GLB and validates the binary glTF layout. That artifact is for the UE Interchange importer; still requires importing skeletal meshes/animations and validating rig scale, foot lock and retargeting. The prototype walker intentionally falls back to simple geometry until real animation assets have been imported and bound.

## V17 integration pass (29 December 2026)
Read [the verified data report and outstanding engine tests](Reports/V17/README.md). The new acquisition also downloads the 1 m DSM and richer GRB detail sources. Generate in the following order:

    python -m pip install -r unreal/Tools/requirements.txt
    python unreal/Tools/fetch_geo.py
    python unreal/Tools/compile_world.py
    python unreal/Tools/make_car.py
    python unreal/Tools/make_surfaces.py
    python unreal/Tools/make_audio.py
    python unreal/Tools/prepare_simulation.py
    python unreal/Tools/prepare_drive_qa.py
    python unreal/Tools/validate.py
    python unreal/Tools/validate_features.py
    python unreal/Tools/audit_expansion.py

Source-level controls: WASD, mouse, Shift sprint, Space jump/brake, E enter/leave nearest stopped car, C camera, L headlights, N GPS destination, Esc settings, F2 save, F3 restore, F5 quality, F6 weather, F7 time, F8 traffic density, F9 pedestrian/cyclist density, F10 photo camera, F11 screenshot, Space/Ctrl rise/lower during photo. The menu exposes quality, weather, time, densities, FOV, motion blur, destination and save/restore.

The Windows script now requires all six CC0 character files, generates the original materials/audio, imports all six skeletal meshes/Idle/Walk/Run assets, runs UE data automation, packages and runs a real packaged walk/drive smoke check. It fails instead of passing if expected assets, a successful editor test report or a successfully exited executable are missing. Self-hosted workflow is provided but requires an authorized runner with UE 5.5 and Visual Studio installed. The previous description of missing systems is the historical V12 baseline; V17 includes source-level implementations as listed in the report. It does NOT mean verified in-engine gameplay. Real foot IK, full official traffic behavior, exact surface classes, complex parking, precise bridge/tunnel/curb physics, and performance profiling are still outstanding.

A separate `-AalstDriveQA` packaged run is mandatory after the smoke test: 24 geographic surface/speed/weather scenarios. See the [scenario report](Reports/V17/drive-qa-scenarios.json). Only their generation is currently verified; no Unreal physics pass is claimed.

## V18: soundtrack, 2K textures and Windows packaging
See [V18 report](Reports/V18/README.md). Original soundtrack in `Data/Music/aalst_day.opus`; `python unreal/Tools/prepare_music.py` needs ffmpeg and builds a looping stereo WAV before UE import. Press M or use Settings to set music volume; saving/restoring preserves the selected level. Surface maps now default to 2048 pixels (override AALST_SURFACE_SIZE with 512/1024/2048/4096).

### Build on an actual Windows PC
1. Install Unreal Engine 5.5 through the Epic Games Launcher, Visual Studio 2022 with Game development with C++ and Windows SDK, Python 3.12, Git and GitHub CLI. Allow adequate free space for UE, derived data, and build output.
2. Open PowerShell, authenticate your own GitHub account with `gh auth login`, clone the branch, then run:
   ```powershell
   git clone --branch pc-v12-unreal https://github.com/jonasoosterlinck/Gta.git AalstDistrict
   cd AalstDistrict
   powershell -NoProfile -File unreal/Tools/build_from_github.ps1
   ```
   The script checks the exact source SHA, finds a successful matching world data run, retrieves artifacts and builds a package. For a custom engine location, add `-UE "D:\UE_5.5"`. No credentials are embedded or uploaded. Do not execute downloaded repositories you do not trust.
3. After successful editor automation + packaged smoke + 24/24 driving tests, launch `AalstDistrict.exe` in the printed timestamped `unreal/Dist` directory. Keep all adjacent PAK/DLL/resource files. The manifest contains the actual package byte count. Alternatively configure a trusted self-hosted Windows runner with labels Windows, X64, unreal-5.5 and installed UE, then dispatch the manual Windows workflow with the matching successful data run ID.

For real performance testing run the packaged executable with `-AalstProfile` (without NullRHI) and inspect `Saved/Profiling/aalst.csv`. GPU VRAM and render quality need separate measurement. The V18 source has not yet been compiled in UE 5.5; Windows package is not represented as delivered.
