# Gecontroleerde V1 testresultaten

Host-engine: Godot 4.8.stable.official.6b1d9928d, headless.

- Stadsopbouw: 25.730 scenery-instanties, 302 kaart-footprints, 15 geparkeerde voertuigen.
- 6 eenvoudige verkeersvoertuigen, 12 voetgangers.
- Simulatie: gelijktijdige joystick + actievinger, lopen, botsing tegen Belfort, instappen, rijden, uitstappen, pauze/hervatten, stadsplan, kwaliteitsstand, dag/avond en reset.
- Resultaat: SMOKE PASS; exitcode 0.
- Niet getest: fysieke Android-multitouch, grafische renderer op GPU, FPS, APK-export/ondertekening/installatie en compatibiliteit met een echt toestel. CI herhaalt simulatie met gepinde Godot 4.4.1.
