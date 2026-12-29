# Local offline test run — 29 December 2026

Generated and verified from actual downloaded GRB/DHM data, not a fictional fixture.
- Full 3.8 km square: 14.44 km²; 1 m DTM, 14,440,000 valid samples, 5.61–30.69 m TAW.
- 1,444 geometry tiles; 6,176,636 triangles; 296,589,032 bytes of raw tile mesh data.
- 23,393 in-bounds building features (23,399 polygon parts); 26 V11 address-linked market profiles; 1,213 interpreted park-tree positions.
- Road topology: 2,480 active clipped lines, 1,839 endpoint nodes, 29 connected components, largest 1,763 nodes. 97 source road features intersect V11 boundary. 89 of 103 V11 boundary exits reconnected by measured outside-ring paths (58 unique return pairs); 14 have no second link. 1,000/1,000 deterministic graph queries passed within largest component. This does not imply all components connect or are drivable.
- 48 grade flags (>20% sampled grade; DTM is not deck/road surface at grade separations), 5 placed estimated deck geometries and 29 unresolved water crossing records. These need independent bridge/road height survey.
- Mesh finite/index checks, height-sampling consistency and 2,812 actual serialized adjacent-tile seam comparisons pass. Numerical error is serialization/interpolation consistency, *not* centimetre survey accuracy.
- UE editor/cook, Windows .exe, gameplay, graphical render and driving physics are **not tested**. Source code is not proof of playability.

See the JSON reports for exact measurements and source hashes.
