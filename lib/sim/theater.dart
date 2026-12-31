import 'dart:math' as math;

import 'terrain.dart';
import 'units.dart';
import 'v2.dart';

enum PlaceKind { city, island }

/// Rótulo del mapa.
class Place {
  Place(Map<String, dynamic> j)
    : name = j['name'],
      at = _v(j['at']),
      kind = PlaceKind.values.byName(j['kind']),
      rank = j['rank'],
      side = j['side'];

  final String name;
  final V2 at;
  final PlaceKind kind;

  /// 1: siempre visible; 2: solo al acercarse.
  final int rank;

  /// Lado del rótulo: n, s, e, w o c (centrado).
  final String side;
}

/// Nombre de un mar, en renglones. [height] es el alto de letra en píxeles del mapa.
class SeaName {
  SeaName(Map<String, dynamic> j) : rows = List.from(j['rows']), at = _v(j['at']), height = (j['size'] as num).toDouble();
  final List<String> rows;
  final V2 at;
  final double height;
}

/// Ventana real de 36 × 24 km: terreno del combate y miniatura de la ciudad.
class Region {
  Region(this.id, Map<String, dynamic> j)
    : min = V2((j['rect'][0] as num).toDouble(), (j['rect'][1] as num).toDouble()),
      max = V2((j['rect'][2] as num).toDouble(), (j['rect'][3] as num).toDouble()),
      land = Terrain.fromJson(j['land']),
      city = j['city'] == null ? null : _v(j['city']),
      port = j['port'] == null ? null : _v(j['port']),
      crop = [
        for (final v in j['crop'] ?? const [0, 0, 1, 1]) (v as num).toDouble(),
      ],
      sites = [for (final s in j['sites']) (SiteKind.values.byName(s[0]), V2((s[1] as num).toDouble(), (s[2] as num).toDouble()))];

  final String id;

  /// Esquinas en píxeles del mapa.
  final V2 min, max;

  /// Parte con contenido de la ficha: izquierda, arriba, derecha y abajo, en fracciones.
  final List<double> crop;

  /// Terreno en metros de combate.
  final Terrain land;
  final V2? city, port;
  final List<(SiteKind, V2)> sites;

  V2 get center => (min + max) * 0.5;
  String get image => 'assets/theater/regions/$id.webp';
  String get card => 'assets/theater/regions/${id}_card.webp';
}

/// Zona real del mapa estratégico. La genera `art/theater/export.py`.
class Theater {
  Theater(Map<String, dynamic> j)
    : name = j['name'],
      image = j['image'],
      size = V2((j['width'] as num).toDouble(), (j['height'] as num).toDouble()),
      kmPerPixel = j['kmPerPixel'],
      start = _v(j['start']),
      field = _v(j['field']),
      _geo = [for (final v in j['geo']) (v as num).toDouble()],
      places = [for (final p in j['places']) Place(p)],
      seas = [for (final s in j['seas']) SeaName(s)],
      sea = Terrain.fromJson(j['sea']),
      regions = {for (final MapEntry(:key, :value) in (j['regions'] as Map<String, dynamic>).entries) key: Region(key, value)};

  /// Oeste, norte (Mercator), píxeles por unidad en cada eje y margen.
  final List<double> _geo;

  static const asset = 'assets/theater/ormuz.json';

  final String name, image;

  /// Mapa en píxeles; [field], campo de batalla en metros.
  final V2 size, start, field;
  final double kmPerPixel;
  final List<Place> places;
  final List<SeaName> seas;
  final Terrain sea;
  final Map<String, Region> regions;

  /// Esquinas de la carta sin su marco: lo que se puede ver y navegar.
  V2 get min => V2(_geo[4], _geo[4]);
  V2 get max => size - min;

  /// Coordenadas geográficas a píxeles del mapa.
  V2 lonLat(double lon, double lat) =>
      V2((lon - _geo[0]) * _geo[2] + _geo[4], (_geo[1] - math.log(math.tan(math.pi / 4 + lat * math.pi / 360))) * _geo[3] + _geo[4]);

  double km(V2 a, V2 b) => a.dist(b) * kmPerPixel;

  /// La región cuyo centro queda más cerca de [p].
  Region nearest(V2 p) => regions.values.reduce((a, b) => a.center.dist(p) <= b.center.dist(p) ? a : b);

  /// Rumbo desde el centro de [r] hacia [p]: por dónde llega la flota.
  double bearing(Region r, V2 p) => math.atan2(p.y - r.center.y, p.x - r.center.x);
}

V2 _v(List<dynamic> p) => V2((p[0] as num).toDouble(), (p[1] as num).toDouble());
