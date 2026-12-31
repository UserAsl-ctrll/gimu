# GIMU

Táctica naval 2D con campaña, en Flutter (Android, iOS y web). *Gimu*: el deber que nunca se termina de pagar.

Mandas el Grupo Siete: tres barcos, un estrecho bloqueado y órdenes que quizá no debas cumplir.

## Cómo se juega

- **Ver sin ser visto.** Tu radar te da alcance, pero delata tu posición. Aviones, helicópteros e islas son la alternativa.
- **Saturar.** Cuatro misiles se derriban; ocho hacen daño; dieciséis hunden. Las andanadas conjuntas llegan a la vez.
- **Aguantar.** Fuego, inundación y averías por zonas. Tú eliges qué se atiende primero.
- **Decidir.** Cada decisión cambia el siguiente combate, los suministros y cuál de los cuatro finales te toca.

Todo es ficticio: países, personas y barcos.

## Estructura

| Carpeta | Qué contiene |
|---|---|
| `lib/sim/` | Simulación en Dart puro, sin Flutter y determinista. |
| `lib/campaign/` | Estado de la partida y guion (`story.dart` tiene todo el texto). |
| `lib/ui/` | Pantallas, mapa táctico, efectos y fichas. |
| `art/` | Barcos e islas como código: Blender genera planta y perfil del mismo modelo. |
| `test/` | Reglas, equilibrio (partidas automáticas) y campaña completa por la interfaz. |

## Comandos

```bash
flutter run                               # jugar
flutter test                              # reglas, equilibrio e interfaz
flutter run -t tool/demo_battle.dart      # combate ya empezado, para revisar el aspecto
tool/build_web.sh                         # web autocontenida en build/play
```

Arte (Python 3.13): `pip install bpy==5.2.6 pillow numpy scipy`, y después `python art/render.py [barco]` o `python art/world.py [isla]`. Con `--draft` sale un borrador en segundos.

## Mapa estratégico

Carta de una zona real (`assets/theater/`), con relieve, costa y calles auténticos. Para generarla, con las dependencias del arte más `pyarrow` y `shapely`:

```bash
python art/theater/fetch.py ormuz DATOS        # descarga los datos (unos 150 MB)
python art/theater/render_map.py ormuz DATOS   # dibuja la carta (--draft para un borrador)
python art/theater/export.py ormuz DATOS       # lugares y rutas; falla si una ruta toca tierra
flutter run -t tool/demo_map.dart              # verla
```

`export.py` va siempre después de `render_map.py`. Las rutas son aproximadas y no sirven para navegar.

Datos: © colaboradores de OpenStreetMap, vía Overture Maps (ODbL), y Mapzen Terrain Tiles. La atribución debe seguir visible en el mapa.

## Añadir contenido

- **Una zona del mapa:** una entrada en `art/theater/zones.py` y los tres pasos de arriba.
- **Un barco:** función en `art/ships.py`, ficha en `lib/sim/specs.dart`.
- **Una operación:** mapa y enemigos en `lib/sim/scenario.dart`, escena y decisión en `lib/campaign/story.dart`. Después, `flutter test` dice si se puede ganar y cuánto castiga.

Tipografía Barlow, licencia OFL (`assets/fonts/OFL.txt`).
