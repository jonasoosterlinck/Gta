# Projectstructuur / uitbreidingsplan

| Bestand | Verantwoordelijkheid |
|---|---|
| scripts/game.gd | Scene-opbouw, camera, lokale save, voertuigselectie, dag/avond, pauze. |
| scripts/city.gd | Statische stadsindeling, landmarks, detailgeometrie, MultiMesh-batching in cellen, botsingen, spawn- en patrouilleroutes. |
| scripts/geometry.gd | Gemeenschappelijke primitieve laag-poly modellen en materialen. |
| scripts/person.gd | CharacterBody3D, loop-/ren-/springmechaniek, procedurele armen/benen, eenvoudige NPC-patrouille. |
| scripts/car.gd | CharacterBody3D arcadevoertuig, acceleratie, stuurgedrag, rem/achteruit, rijdende AI en mechanische motortoon. |
| scripts/hud.gd | CanvasLayer-landscape-interface, multitouch joystick, swipe-camera, acties, minimap, stadsplan en pauzemenu. |
| tests/smoke.sh | Start de ingebouwde integratietest met Godot headless. |

## Stadscoördinaten

Een Godot-eenheid staat ongeveer voor een meter in de spelwereld. X oost-west, Z noord-zuid. Wereldbegrenzing ±205 m (410 bij 410 m). De markt ligt rond (0,0), de Denderzone aan X≈181. Dit is een fictieve speelbare layout met lokale landmarks; geen geodetische schaal of werkelijke wegposities.

`City.car_spawns`, `City.traffic_routes`, `City.pedestrian_routes` zijn expliciete spawn- en routegegevens. `City.map_blocks` voedt de kaart. `City.piece()` voegt instanced geometry toe, `City.solid()` voegt botsingsvolumes toe. De generator gebruikt een vaste random seed voor consistente reconstructie.

## Aanbevolen vervolgstappen

1. V2: echte Aalsterse weg- en gebouwgeometrie (bijvoorbeeld geodata met correcte licentie/attributie), meer landmarks en grotere districten.
2. V3: eigen uitgewerkte 3D-character- en voertuigmeshes (.glb), materiaaltexturen, verbeterde animaties, echte voetgangers- en verkeerspathfinding.
3. V4: optionele missies, interactiepunten, geld of beloningen. Luister op de signals `vehicle_entered`, `vehicle_exited` en `district_changed`; koppel toekomstige systemen los aan de game.
4. V5: geluidslandschap, toegankelijkheidsinstellingen, graphicsprofielen en benchmarks op verschillende Android-toestellen.

Voor grotere maps: stadsdata per district laden/unloaden, schaalbare collision/LOD, lokale navigatiemeshes, stabiele vehicle IDs en een versieerbaar save-schema. Houd app-ID en signing key ongewijzigd.

## Beeldmateriaal

Alle 3D-modellen in V1 zijn procedurele, originele geometrie zonder externe game-assets. De motorloop is een originele gesynthetiseerde mechanische toon, geen muziek. De app bevat geen soundtrack.

De gebouwen zijn vereenvoudigde eigen interpretaties, bedoeld om het gevoel van de stad te geven. Er zijn geen officiële modellen, scans of foto-texturen in dit pakket.

`Preview_3D.png` en `Preview_Stad.png` zijn Blender-renders die gegenereerd zijn met de werkelijke meshes, transformaties en kleuren van deze Godot-stadsopbouw. Andere renderer, belichting en camera, en geen HUD-overlay. Ze tonen dus geen werkelijke Android-screenshot.
