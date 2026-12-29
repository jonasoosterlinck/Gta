
## V3 Geographic source
Digitaal Vlaanderen — Grootschalig Referentiebestand (GRB), Digitaal Hoogtemodel Vlaanderen / LiDAR. Open geographic data (CC BY 4.0 / Flemish open data reuse terms; preserve attribution). https://www.vlaanderen.be/digitaal-vlaanderen
OpenStreetMap contributors — street names / landmarks, ODbL: https://www.openstreetmap.org/copyright
The source geometry and procedurally authored building detail are preserved from the approved V3 visual source. Approximate architectural details, not surveyed façade scans.
MakeHuman Community — base.obj and default_weights.mhw are CC0 assets: https://github.com/makehumancommunity/makehuman ; original clothing/gait generation in tools/build_people.py.

## V8 street-specific assets
- Street ownership and public-space classification are authored approximations using the surveyed geometry; not official surveyed curb widths. City of Aalst car-free sector reference: https://aalst.be/sites/default/files/2023-08/aanvullend_blijvend_politiereglement_autovrij_gebied.pdf
- Architectural descriptions: Agentschap Onroerend Erfgoed (Molenstraat, Nieuwstraat, Kattestraat, Keizersplein, Beurs van Amsterdam), https://inventaris.onroerenderfgoed.be. Utopia and Hotel van Langenhove coordinate references: OpenStreetMap contributors via Mapcarta; 't Gasthuys OSM way 114380861; Beurs object coordinates Wikimedia Commons, Johan Allard. No photos copied into the game.
- MakeHuman CC0 adult male/female targets from makehumancommunity/makehuman, target file CC0 headers preserved, original jacket and denim textures and gait.
- 103 distinct physically based street material sets, each containing color, normal and roughness/ambient occlusion maps. Textures are used at runtime via street-specific surface bindings and lazy loading.


## PC V10
GRB vector snapshot: Digitaal Vlaanderen, WFS GRB https://geo.api.vlaanderen.be/GRB/wfs,
layers GBG (building footprints), WBN (road surface), Wegsegment (street names),
WTZ (water), SBN (rail), Lambert 72 bbox 125940,180000,127940,182000.
Public geographic data, https://www.vlaanderen.be/digitaal-vlaanderen.
Outer building heights and façades, curb widths, terrain extrapolation are modeled, not surveyed.
Original procedural materials and CC0 MakeHuman geometric characters; no assets from another game reused.

PC facial / hand albedo: MakeHuman official system assets pack (CC0), https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip . The game uses six actual skin textures on the exposed clothed-character faces/hands.

Fitted CC0 MakeHuman casual outfits, shoes and alpha-masked hair meshes from the same pack, transferred to the original rig via the proxy maps.

## PC V11: park, connected outer roads and Grote Markt
Digitaal Vlaanderen GRB WFS (GBG, WBN, WTZ, SBN, Wegsegment, address layer): 
https://geo.api.vlaanderen.be/GRB/wfs — Lambert 72 bbox 125540,179600,128340,182400.
Summer 2024 and winter 2026 aerial photography from Digitaal Vlaanderen used for interpreting the park outline, paths and canopy only; no orthophotos included in the game.
Park reference: https://aalst.be/vrije-tijd/stadspark . Architectural reference: https://inventaris.onroerenderfgoed.be/ and Google Maps Street View, 2019 visual reference only; no Google photos or imagery copied into game.
Facade meshes, park meshes, sports markings, foliage and props are original modeled interpretations; exact measured contemporary façade geometry is not claimed.
