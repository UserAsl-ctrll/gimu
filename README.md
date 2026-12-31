# GIMU

RPG naval de mundo abierto en 2D, en Flutter (Android, iOS y web). *Gimu*: el deber que nunca se termina de pagar.

Mandas el Grupo Siete en un Estrecho de Ormuz entero y vivo: 380 × 330 km de costa real, con su tráfico, sus convoyes y un enemigo que patrulla, caza, se retira a reparar y contraataca aunque no hagas nada.

## Cómo se juega

- **Un solo mundo.** No hay pantalla de combate, ni capítulos, ni cortes. Si dos fuerzas se encuentran, pelean allí donde están mientras todo lo demás sigue navegando. La cámara solo la mueve quien juega. El reloj, eso sí, afloja solo cuando hay fuego.
- **Tú decides el qué.** Ir, patrullar, atacar, liberar, escoltar, amarrar, ataque aéreo y una postura (silencio, defensa o caza). El cómo es cosa de los comandantes: buscan con los helicópteros, se ponen a tiro, lanzan para que todo llegue a la vez, se cubren unos a otros de los misiles y rompen el contacto si se quedan sin munición.
- **Da tiempo a defenderse.** Un misil tarda decenas de segundos en llegar. Hay cazas, defensa de zona, cañones, señuelos y quiebros antes del impacto.
- **Tripulaciones que crecen.** Cada barco tiene un comandante con nivel y habilidades que eliges, hoja de servicio y averías por sistemas. Con renombre asciendes, y mandas más barcos.
- **Encargos.** Salen de lo que pasa en el mundo: escoltar grano, cazar, apresar convoyes, rescatar, fotografiar, liberar. Las llamadas de radio esperan un rato; si no contestas, decide el silencio.
- **Sin final forzado.** Perder la flota trae un relevo y consecuencias. Liberarlo todo no apaga el mundo: Vorn vuelve.

| Gesto | Qué hace |
|---|---|
| Arrastrar, pellizcar | Moverse y acercarse, de la carta entera a la cubierta de un barco |
| Tocar el mar | Ir allí, o patrullar la zona |
| Arrastrar desde un grupo | Orden directa: mar, enemigo, base o convoy |
| Tocar un barco, una base o un contacto | Su ficha, sin parar el mundo |
| Tocar dos veces un grupo de la barra | La cámara lo acompaña |
| Tocar una flecha del borde | Ir hasta allí |

La geografía es real; los países, las personas y la guerra son ficticios. Las distancias están comprimidas (1 km real son 250 m de juego) y el reloj del mundo va cuatro veces más deprisa que el de los barcos; los cascos van a su tamaño.

## Estructura

| Carpeta | Qué contiene |
|---|---|
| `lib/sim/` | Simulación en Dart puro, sin Flutter y determinista. |
| `lib/sim/combat.dart` | La física de todo el mundo a la vez: detección, misiles, defensa, vuelos, daños. |
| `lib/sim/squad.dart` | Cómo cumple un grupo una orden. Es el mismo cerebro para los dos bandos. |
| `lib/sim/helm.dart` | Cómo se mueve un casco y cómo guarda su puesto en la formación. |
| `lib/world/` | El mundo (`world.dart`), las bases, el mando de Vorn (`staff.dart`), los encargos (`quests.dart`) y la radio (`story.dart`). |
| `lib/ui/` | Una pantalla (`world_screen.dart`), un dibujo (`world_painter.dart`) y las fichas (`sheets.dart`). |
| `lib/ui/map_view.dart` | La cámara y los gestos. Nunca enseña nada fuera del mapa. |
| `lib/ui/sprites.dart` | Cómo se separa una nave del agua: sol, sombra, espuma y estela. Nunca con contornos. |
| `art/` | Barcos, mar, mapa y ciudades como código. Blender genera planta y perfil de cada barco del mismo modelo. |
| `test/` | Reglas del combate, vida del mundo, gestos y una partida por la interfaz en cuatro tamaños de pantalla. |

## Comandos

```bash
flutter run                               # jugar
flutter test                              # reglas, equilibrio e interfaz
flutter run -t tool/demo_world.dart       # un momento concreto del mundo, para revisar el aspecto
dart run tool/autoplay.dart 1 60 -v       # una partida automática: semilla y horas de reloj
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

La misma miniatura es la ciudad del mapa, de lejos y de cerca, y la foto de su ficha.

Datos: © colaboradores de OpenStreetMap, vía Overture Maps (ODbL), y Mapzen Terrain Tiles. La atribución debe seguir visible en el mapa.

## Añadir contenido

- **Una zona del mapa:** una entrada en `art/theater/zones.py` y los pasos de arriba.
- **Un barco:** función en `art/ships.py`, ficha en `lib/sim/specs.dart`.
- **Una base:** su región en `zones.py` y su ficha en `lib/world/bases.dart`. Después, `tool/autoplay.dart` dice si se puede liberar.
- **Un encargo:** un `QuestKind` y cuándo aparece, en `quests.dart`.
- **Una llamada:** una entrada en `story.dart` y su efecto en `World.answer`.

Tipografías Barlow y Josefin Sans, licencia OFL (`assets/fonts/`).
