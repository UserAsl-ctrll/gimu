# GIMU

Táctica naval 2D con campaña, en Flutter (Android, iOS y web). *Gimu*: el deber que nunca se termina de pagar.

Mandas el Grupo Siete: tres barcos y el Estrecho de Ormuz bloqueado. Libera Bandar Abbas antes de que Dubái se quede sin comida.

## Cómo se juega

**En el mapa** corre el tiempo:

- **Moverse sin que te vean.** Los círculos rojos son lo que vigila Vorn. Cuando dos flotas se encuentran, empieza el combate. Si llegas en silencio y nadie os ha visto, aún puedes pasar de largo.
- **Alimentar Dubái.** Envía convoyes de grano y protégelos. Es el reloj de la partida.
- **Cortar suministros.** Una base sin convoyes tiene menos misiles.
- **Liberar.** Jasab te da puerto en mitad del Estrecho; Larak, sus ojos; Abu Musa cierra la entrada de refuerzos.

**En combate** mandas barco a barco sobre la costa real:

- **Mandar, no pulsar.** Una orden de ataque se cumple sola: los barcos se ponen a tiro y disparan juntos. Con fuego libre, la escolta responde a lo que tenga a tiro una vez empezado el combate; con alto el fuego, espera.
- **Gobernar.** Cada casco vira con su inercia y pierde arrancada al girar. La línea de rumbo es la derrota que hará de verdad.
- **Saturar.** Cuatro misiles se derriban; ocho hacen daño; dieciséis hunden. Las andanadas conjuntas llegan a la vez.
- **Aguantar.** Fuego, inundación y averías por zonas. Los daños siguen ahí en el siguiente combate, los tuyos y los suyos.

**Con los dedos:**

| Gesto | En el mapa | En combate |
|---|---|---|
| Arrastrar el mapa, pellizcar | Moverse y acercarse | Igual |
| Arrastrar desde un barco | Poner rumbo, o perseguir a un grupo | Mover, o atacar a ese enemigo |
| Tocar | Abrir la ficha de una ciudad o un grupo | Ficha rápida; deslizar arriba la abre entera |
| Tocar una flecha del borde | | Ir hasta ese barco |
| Tocar dos veces un barco de la barra | | La cámara lo acompaña |

De lejos se ven iconos; de cerca, cada barco y avión con su detalle.

Tus decisiones cambian la guerra y cuál de los seis finales te toca. La geografía es real; los países, las personas y la guerra son ficticios.

## Estructura

| Carpeta | Qué contiene |
|---|---|
| `lib/sim/` | Simulación en Dart puro, sin Flutter y determinista. |
| `lib/sim/helm.dart` | Cómo se mueve un casco. Lo usan el barco y la línea de rumbo. |
| `lib/campaign/` | La guerra en el mapa (`war.dart`), las bases (`bases.dart`), la partida y el guion (`story.dart`). |
| `lib/ui/` | Pantallas, mapa, combate, efectos y fichas. |
| `lib/ui/map_view.dart` | La cámara y los gestos, los mismos para el mapa y el combate. La cámara nunca enseña nada fuera del mapa. |
| `lib/ui/sprites.dart` | Cómo se separa una nave del agua: sol, sombra, espuma y estela. Nunca con contornos. |
| `lib/ui/coach.dart` | El tutorial: una lista de pasos que se superan haciéndolos. |
| `art/` | Barcos, mar, mapa y ciudades como código. Blender genera planta y perfil de cada barco del mismo modelo. |
| `test/` | Reglas, equilibrio (partidas automáticas) y campaña completa por la interfaz y gestos en pantalla de móvil. |

## Comandos

```bash
flutter run                               # jugar
flutter test                              # reglas, equilibrio e interfaz
flutter run -t tool/demo_war.dart         # mapa a mitad de campaña, para revisar el aspecto
flutter run -t tool/demo_battle.dart      # combate ya empezado
tool/build_web.sh                         # web autocontenida en build/play
```

Barcos (Python 3.13): `pip install bpy==5.2.6 pillow numpy scipy`, y después `python art/render.py [barco]`. Con `--draft` sale un borrador en segundos.

## Mapa y ciudades

Costa, calles y relieve reales de una zona (`assets/theater/`), sin Blender. Hace falta `pip install pillow numpy scipy shapely contourpy pyarrow`:

```bash
python art/theater/fetch.py ormuz DATOS          # descarga los datos (unos 150 MB)
python art/theater/render_map.py ormuz DATOS     # la carta azul
python art/theater/cities.py ormuz DATOS         # ciudades y puertos en miniatura
python art/theater/export.py ormuz DATOS         # mar navegable y objetivos; siempre el último
```

Cada dibujo sale dos veces: una imagen (`.webp`) para verlo de lejos y sus vectores (`.vec.json`) para verlo nítido de cerca.

La misma miniatura es la ciudad del mapa, la foto de su ficha y el terreno del combate.

Datos: © colaboradores de OpenStreetMap, vía Overture Maps (ODbL), y Mapzen Terrain Tiles. La atribución debe seguir visible en el mapa.

## Añadir contenido

- **Una zona del mapa:** una entrada en `art/theater/zones.py` y los pasos de arriba.
- **Un barco:** función en `art/ships.py`, ficha en `lib/sim/specs.dart`.
- **Una base:** su región en `zones.py`, su ficha en `lib/campaign/bases.dart` y sus órdenes en `story.dart`. Después, `flutter test` dice si se puede ganar y cuánto castiga.
- **Una decisión:** un capítulo en `story.dart` y su efecto en `Campaign.choose`.

Tipografías Barlow y Josefin Sans, licencia OFL (`assets/fonts/`).
