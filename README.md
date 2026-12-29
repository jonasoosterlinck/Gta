# Aalst District — V10 PC Edition

Windows x64 branch. 2 × 2 km real GRB city expansion, six original MakeHuman variants, Forward+ graphics, keyboard/mouse. Android V9 is retained on main. See `docs/PC_README.txt` for launch; build using `.github/workflows/windows.yml` or `tools/build_pc.sh`.

## Historical Android development notes

# Aalst District — V3: Echte stadsgeometrie

Een **origineel, volledig offline 3D free-roam-spel voor Android**, in een gedetailleerde, stilistisch realistische stadsstijl. De speelwereld volgt de werkelijke geografische ligging van de straten, het terrein en gebouwcontouren in Aalst. Gevels, ornamenten en straatmeubilair zijn deels gereconstrueerde benaderingen, geen fotogrammetrische scans.

## Spelen

De game start meteen op de Grote Markt. Je kan vrij wandelen, rennen, springen, instappen in geparkeerde auto's en rijden. De auto's hebben arcadebesturing en botsingen. Het verkeer en de voetgangers volgen demonstratieroutes. Er zijn geen missies, interieurs of echte navigatie in deze versie.

| Bediening | Android (landscape) | Desktop |
|---|---|---|
| Wandelen / sturen | Linker joystick | W A S D |
| Camera | Veeg over vrije rechterhelft | Linker muisknop ingedrukt + slepen / pijlen |
| Rennen | RUN vasthouden | Shift |
| Springen | ↑ | Spatie |
| In-/uitstappen | AUTO / UIT | E |
| Gas | ▲ GAS / joystick vooruit | W |
| Rem / achteruit | ▼ REM / joystick achteruit | S |
| Camera-afstand | CAM | C |
| Stadsplan | Tik op minimap | M |
| Pauze | II | Esc |
| Terug naar start | Pauzemenu | R |

Rijd langzaam of stop voor je uitstapt. Loop dicht bij een stilstaande geparkeerde auto om in te stappen. De linker joystick blijft actief terwijl je met een andere vinger een actieknop gebruikt.

## APK bouwen via GitHub

1. Maak een **nieuwe GitHub-repository** (bij voorkeur privé).
2. Pak de ZIP uit en zet de **inhoud** ervan in de hoofdmap van de repository: `project.godot`, `scripts/`, `scenes/`, `assets/`, `export_presets.cfg` en vooral de verborgen map `.github/workflows/`.
3. Commit/push naar `main` of `master`, of open **Actions → Build Aalst District APK → Run workflow**.
4. Wanneer de job groen is: open de run, klik op het artifact **Aalst_District_V3_Build_…**, pak het uit en installeer de APK.
5. Android kan vragen om toestemming om APK's buiten Play Store te installeren.

De workflow genereert 22 1024px kleur- en normalmaps plus een 2048px panorama voor wolken, en installeert Godot **4.4.1-stable**, de bijpassende exporttemplates, Java 17 en Android SDK 34. De eerste build downloadt veel data. Het resultaat is voor ARM64-Android-toestellen. Er worden geen internetmachtigingen gevraagd door het spel.

### Kies vóór de eerste permanente installatie een vaste signing key

Zonder secrets bouwt de workflow een test-APK met een **tijdelijke** debug-sleutel en een aparte app-ID `be.gravix.aalstdistrict.test`. Testbuilds zijn daardoor gescheiden van permanente releases, maar onderling niet gegarandeerd updatebaar. Wil je dat toekomstige versies over de huidige app installeren en opgeslagen voortgang behouden, maak dan vooraf één permanente sleutel en bewaar die zelf offline:

```bash
keytool -genkeypair -v -keystore aalst-release.jks -alias aalst -keyalg RSA -keysize 2048 -validity 10000
```

Gebruik dezelfde wachtwoorden voor de keystore en key. In Windows PowerShell:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("aalst-release.jks"))
```

Op Linux:

```bash
base64 -w 0 aalst-release.jks
```

Voeg in GitHub onder Settings → Secrets and variables → Actions drie repository secrets toe:

- `ANDROID_KEYSTORE_BASE64`: base64 van de eigen JKS;
- `ANDROID_KEY_ALIAS`: aalst (of jouw gekozen alias);
- `ANDROID_KEYSTORE_PASSWORD`: het wachtwoord.

Met alle drie de secrets exporteert de workflow een permanent ondertekende release-APK. Sleutels en wachtwoorden staan bewust niet in dit project. Bewaar bij alle versies dezelfde package ID `be.gravix.aalstdistrict`, dezelfde keystore en laat GitHub Actions de `version/code` automatisch verhogen met het buildnummer. Verwijder de app niet als je lokale data wil behouden.

## Lokaal ontwikkelen

Installeer Godot 4.4.1 (of een geschikte latere 4.x-versie). Genereer vóór de eerste import de PBR-texturen met `python -m pip install numpy Pillow && python tools/make_materials.py`, open `project.godot`, druk F6/F5. De stad wordt runtime gegenereerd: de hoofdscene heeft daarom geen vooraf geplaatste gebouwen in de editor. F5 toont het spel. Geen extra plug-ins of externe assets nodig.

Testen (Linux):

```bash
bash tests/smoke.sh
```

De test laat de echte GDScript-simulatie starten en controleert stadsopbouw, lopen, instappen, rijden, uitstappen, pauze, kaart, dag/avond, kwaliteit en reset.

## Bewaren

De positie, kijkrichting, geselecteerde auto, dag/avond en kwaliteitsinstelling worden lokaal bewaard in `user://aalst_progress_v1.json`. Er is geen account, cloud, netwerk of telemetrie. Het pauzemenu heeft een reset naar de Grote Markt.

## Status / bekende beperkingen

- V2 bevat 74.973 scenery-instanties, 313 gebouw-footprints, compactere historische winkelstraten, monumentale hal, nieuwe gevels, bogen, klokdetails, planten, terrassen, afgeronde auto’s en gearticuleerde personages. Eigen gestileerd-realistische 3D-geometrie; geen 1:1 fotorealistische scan of bestaande game-assets.
- Godot 4.8 headless V2 gameplaytest geslaagd; Godot 4.4.1 wordt in de workflow opnieuw geïmporteerd en getest. Op fysiek Android-toestel nog niet getest.
- De workflow en exportpreset zitten in het pakket; de daadwerkelijke Android APK-export en installatie moeten nog via GitHub worden getest. Er is hier geen Android SDK/emulator of fysiek toestel voor het testen van GPU-beeld, multitouch, geluid en FPS.
- 3D-voorbeelden zijn offline renders van de gegenereerde spelgeometrie (Blender-belichting), geen echte Android-screenshots.
- Botsingen en verkeerslogica zijn bewust arcade/eenvoudig. Geen pathfinding door de gehele stad, missies, schade, politie, wapens, interieurs, multiplayer of realistische rijfysica.
- Grafische standen: Batterij (60% 3D-resolutie, 30 fps limiet, schaduw uit), Gebalanceerd (80%, 60 fps limiet, 2x MSAA), Ultra (100%, 60 fps limiet, 4x MSAA en 4K-schaduwkaart). Vulkan Mobile renderer, wereldgetextureerde PBR-materialen en celgebonden MultiMesh-detailafstanden. Werkelijke FPS hangt af van toestel, temperatuur en resolutie.

Zie `docs/ARCHITECTUUR.md` voor uitbreidingspunten.

## V3 — echte stadsgeometrie
De eerder goedgekeurde kaart is de speelwereld: 711.554 m² met een onregelmatige grens, op een 1 km² achtergrond. 2.554 footprint-onderdelen uit de geografische bron, 124 tegels, 313 straatsegmenten, LiDAR-terrein en boomlocaties. De overige architectonische gevels en inrichting zijn benaderingen, geen fotogrammetrische scans. De 42 voetgangers volgen routes op de geografische kaart. De 18-botten personages met kleding en drie in-place animaties zijn gebaseerd op het CC0 MakeHuman mesh en gewichten. Stadspark valt buiten het speelgebied.

Build: `python tools/make_materials.py && python tools/build_world.py && python tools/build_people.py` (numpy en Pillow), vervolgens Godot import, smoke-test en Android-export. De `*.part*` bestanden zijn de gecomprimeerde brondata; de build voegt ze automatisch samen. V3 gebruikt een eigen savebestand vanwege de gewijzigde coördinaten.

## V7 — City Life (V4–V7 integration)
The geographic V3 map and boundary are unchanged. This is a more playable free-roam
vertical slice, not a finished production-scale open-world game.
- V4: tiled HD original window/shop interior-reflection atlases, emissive window masks,
  separate plaster PBR textures, continuous clock, three weather modes, rain and locally
  pooled street/vehicle lights; eight skeletal action clips.
- V5: traffic signals/crossing interactions, traffic following and spacing/yielding,
  more pedestrians, seated café visitors, phone/talk/idle stops, taxis, buses, bikes and
  municipal patrol models. Signals and shop signs are invented game scenery, not surveyed.
- V6: braking, reverse, inertia and wet grip, fuel and condition indicators, simulated
  gears/RPM, horn, handbrake, indicators, lights, first-person camera and bicycle riding.
  Vehicles remain kinematic approximations, not a full suspension/tire simulation.
- V7: six accessible instanced interior rooms attached to verified real facade
  positions: café, store, wardrobe, repair garage, apartment, station waiting room.
  They contain furnishings, collision, interactive service points and exits. Interiors
  and fictional shop names are artistic approximations; no actual private interiors.
- Saved locally: time, weather, clothing, energy, visited buildings, vehicle status,
  current exterior location. Previous V3 save locations are not migrated.
- Touch: ACTIE to enter vehicles/rooms or use counters. RUN and jump; CAM cycles
  three perspectives; vehicle HUD includes lights, horn and handbrake. Pause provides
  weather, day/night, graphics, reset and map. Map markers show accessible rooms.
- Build: `python tools/make_materials.py && python tools/make_facade_textures.py && python tools/build_world.py && python tools/build_people.py`.
- Headless smoke tests verify the core systems. Actual S25 Ultra FPS and thermal
  behavior require physical device testing. Future V8+ economy/missions/story/park are
  intentionally not included.

## V9 – outdoor-only QA and free roam
V9 removes building interiors, energy/stamina, and fuel/refueling completely. Vehicle entry, vehicle condition, traffic, weather, the street catalogue, and all 35 settings remain. The full edition retains the 1.22 GB PBR street library; the optional compact QA edition uses the same geometry and gameplay but 1536px maximum street atlases for easier installation. Both are built from the same commit.

The 1,000 deterministic real-physics walkthrough trials start at all 73 street anchors (750 walk/250 run legs, 100 local-crowd trials, 200 pause/map scenarios, 50 vehicle checks, 40 traffic setting checks). Local V8 baseline: 214 affected scenarios; V9: zero flagged scenarios in that test set. See `docs/V9_WALKTHROUGH.md`. The tests are short targeted runs, not full manual phone sessions. Android performance remains device-dependent.

