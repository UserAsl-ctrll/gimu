import 'dart:math' as math;

import 'terrain.dart';
import 'units.dart';
import 'v2.dart';

/// El mundo mide la cuarta parte del real y su reloj corre cuatro veces más deprisa. Así los barcos se ven,
/// navegan a su velocidad de verdad y tardan entre dos puertos lo que tardarían.
abstract final class Scale {
  static const clock = 4.0, perKm = 250.0, hour = 3600 / clock;
}

enum PlaceKind { city, island }

/// Rótulo del mapa.
class Place {
  Place(Map<String, dynamic> j, double k)
    : name = j['name'],
      at = _v(j['at']) * k,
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

/// Nombre de un mar, en renglones. [height] es el alto de letra.
class SeaName {
  SeaName(Map<String, dynamic> j, double k) : rows = List.from(j['rows']), at = _v(j['at']) * k, height = (j['size'] as num) * k;
  final List<String> rows;
  final V2 at;
  final double height;
}

/// Ventana real de 36 × 24 km donde el mapa tiene detalle de ciudad.
class Region {
  Region(this.id, Map<String, dynamic> j, double k, V2 field)
    : min = V2((j['rect'][0] as num).toDouble(), (j['rect'][1] as num).toDouble()) * k,
      max = V2((j['rect'][2] as num).toDouble(), (j['rect'][3] as num).toDouble()) * k,
      port = j['port'] == null ? null : _v(j['port']) * k,
      crop = [
        for (final v in j['crop'] ?? const [0, 0, 1, 1]) (v as num).toDouble(),
      ],
      _sites = [for (final s in j['sites']) (SiteKind.values.byName(s[0]), V2((s[1] as num) / field.x, (s[2] as num) / field.y))];

  final String id;
  final V2 min, max;

  /// Parte con contenido de la ficha: izquierda, arriba, derecha y abajo, en fracciones.
  final List<double> crop;
  final V2? port;
  final List<(SiteKind, V2)> _sites;

  Iterable<(SiteKind, V2)> get sites => _sites.map((s) => (s.$1, V2(min.x + s.$2.x * (max.x - min.x), min.y + s.$2.y * (max.y - min.y))));
  V2 get center => (min + max) * 0.5;
  String get image => 'assets/theater/regions/$id.webp';
  String get card => 'assets/theater/regions/${id}_card.webp';
}

/// El Estrecho real, en metros del mundo. Lo genera `art/theater/export.py`.
class Theater {
  factory Theater(Map<String, dynamic> j) => Theater._(j, (j['kmPerPixel'] as num) * Scale.perKm);

  Theater._(Map<String, dynamic> j, this.unit)
    : name = j['name'],
      image = j['image'],
      size = V2((j['width'] as num).toDouble(), (j['height'] as num).toDouble()) * unit,
      start = _v(j['start']) * unit,
      _geo = [for (final v in j['geo']) (v as num).toDouble()],
      places = [for (final p in j['places']) Place(p, unit)],
      seas = [for (final s in j['seas']) SeaName(s, unit)],
      sea = Terrain.fromJson(j['sea'], unit),
      regions = {
        for (final MapEntry(:key, :value) in (j['regions'] as Map<String, dynamic>).entries) key: Region(key, value, unit, _v(j['field'])),
      };

  static const asset = 'assets/theater/ormuz.json';

  /// Metros del mundo por píxel de la carta.
  final double unit;

  /// Oeste, norte (Mercator), píxeles por unidad en cada eje y margen.
  final List<double> _geo;
  final String name, image;
  final V2 size, start;
  final List<Place> places;
  final List<SeaName> seas;
  final Terrain sea;
  final Map<String, Region> regions;

  /// Esquinas de la carta sin su marco: lo que se puede ver y navegar.
  V2 get min => V2(_geo[4], _geo[4]) * unit;
  V2 get max => size - min;

  V2 lonLat(double lon, double lat) =>
      V2((lon - _geo[0]) * _geo[2] + _geo[4], (_geo[1] - math.log(math.tan(math.pi / 4 + lat * math.pi / 360))) * _geo[3] + _geo[4]) * unit;

  /// La región cuyo centro queda más cerca de [p].
  Region nearest(V2 p) => regions.values.reduce((a, b) => a.center.dist(p) <= b.center.dist(p) ? a : b);
}

V2 _v(List<dynamic> p) => V2((p[0] as num).toDouble(), (p[1] as num).toDouble());
