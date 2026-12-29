#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
AALST_MATERIAL_SIZE=2048 python tools/make_materials.py
python tools/make_facade_textures.py
AALST_PEOPLE_TEXTURE=2048 python tools/v8_people_textures.py
python tools/pc_skin_textures.py
python tools/v8_geo.py
python tools/v8_heritage.py
python tools/build_world.py
python tools/pc_expand.py
python tools/pc_decor.py
python tools/v11_roads.py
python tools/v11_expand.py
python tools/v11_park.py
python tools/v11_market.py
for s in male female; do for i in 0 1 2; do python tools/build_people.py "$s" "$i"; done; done
ATLAS_WORKERS=4 python tools/v8_atlases.py
"$GODOT" --headless --editor --path . --import --quit
mkdir -p build
"$GODOT" --headless --path . --export-release "Windows Desktop" build/Aalst_District_PC.exe
