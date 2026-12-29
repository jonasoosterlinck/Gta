# V2.1 grafische upgrade — testresultaten
- Godot 4.8 headless: 74.973 scenery-instanties, 313 kaart-footprints, 16 geparkeerde auto's.
- Gameplay-smoketest: simultane bediening, lopen, botsen, rijden, parkeren, kaart, dag/avond en kwaliteitsstand geslaagd.
- 23 originele, reproduceerbare textuurassets gegenereerd. 22 PBR-kleur/normalmaps + wolkenpanorama.
- Android CI herhaalt import, tests, export en cryptografische handtekeningcontrole.
- Nog niet geverifieerd: werkelijke Vulkan-rendering, frame rate, warmte en installatie op de Samsung S25 Ultra.
- Test-APK heeft tijdelijke signing, aparte test package-ID. Permanente release vereist secrets.
