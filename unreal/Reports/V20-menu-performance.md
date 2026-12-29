# V20 – usable menus and laptop performance profile

Target hardware supplied by player: Intel Core i9-12900H (14 cores, 20 threads), 31.7 GiB usable RAM, NVMe SSD, Intel Iris Xe and an unspecified NVIDIA GeForce RTX laptop GPU. Dedicated VRAM and exact discrete model were not provided. Do not treat shared Iris Xe memory as RTX VRAM.

## Changes
- Replaced canvas hitboxes with a native Slate overlay: five pages, actual buttons, keyboard focus, scrollable content, Escape/resume, quit confirmation, save/load status and pause. Preferences use GameUserSettings and persist separately from saved world progress.
- First launch of this revision selects Balanced, borderless, 85% render scale, 60 FPS cap, medium world density, medium scalability with higher texture/AA quality. User can change profiles, FPS limit (including unlimited), screen mode, resolution, VSync, render scale, FOV, music, weather, time, world activity, sight distance, FPS display and minimap. No artificial storage cap or change to source city assets.
- Displays actual RHI adapter name, last gameplay tick FPS/frame duration, tile count and system RAM (not process RAM). No VRAM measurement or claimed RTX selection.
- Indexed minimap segments by 100m cells, cached local candidates; stream collision-critical neighboring tiles immediately and outer rings incrementally. Environment refresh throttled to four times/sec; precipitation transforms to at most 30 Hz; balanced night lights limited to 12 nearby dynamic lamps. Full map retained.
- Fixed outdated editor automation material limit (19 to 97 V19 palette IDs). Added native setting range automation test and offline source/spatial preflight. Preserved explicit drive QA requirement and show log tail on missing marker.
- Allows reuse only of the verified successful V19 artifact across explicit runtime-only file changes. Geography and asset generators unchanged.

## Local validation
- Real routes: 44,961 segments. 1,000 sampled map positions retained every visible segment; average 1,533 candidates (3.4% of whole map).
- 1,000 simulated adjacent tile transitions verified near-ring inclusion, bounds, no duplicate pending tiles, completed target radius, one queued tile per step.
- 23 setting/action names have matching C++ handlers; C++ delimiter sanity check passed.
- Native menu interaction, actual FPS/VRAM, UE5.9 compilation, and new Windows package not verified here. User should test on Windows and select the discrete GPU via Windows per-app graphics settings if necessary. Balanced is a starting point, not measured FPS guarantee.
