import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/services.dart' show rootBundle;

enum PlaceKind { country, city, island }

class Place {
  Place(Map<String, dynamic> j)
    : name = j['name'],
      at = _offset(j['at']),
      kind = PlaceKind.values.byName(j['kind']),
      rank = j['rank'],
      side = j['side'];

  final String name;
  final Offset at;
  final PlaceKind kind;

  /// 1: siempre visible; 2: solo al acercarse.
  final int rank;

  /// Lado del rótulo: n, s, e, w o c (centrado).
  final String side;
}

/// Ruta marítima recorrible por distancia, en píxeles del mapa.
class Lane {
  Lane(List<dynamic> j) : points = [for (final p in j) _offset(p)] {
    var d = 0.0;
    for (var i = 0; i < points.length; i++) {
      if (i > 0) d += (points[i] - points[i - 1]).distance;
      _at.add(d);
    }
  }

  final List<Offset> points;
  final List<double> _at = [];

  double get length => _at.last;

  /// Posición y rumbo a [d] píxeles del inicio.
  (Offset, double) sample(double d) {
    var lo = 0, hi = _at.length - 1;
    while (hi - lo > 1) {
      final m = (lo + hi) >> 1;
      _at[m] <= d ? lo = m : hi = m;
    }
    final v = points[hi] - points[lo];
    return (points[lo] + v * ((d - _at[lo]) / (_at[hi] - _at[lo])).clamp(0.0, 1.0), v.direction);
  }
}

/// Zona real del mapa estratégico. La genera `art/theater/export.py`.
class Theater {
  Theater(Map<String, dynamic> j)
    : name = j['name'],
      image = j['image'],
      size = Size((j['width'] as num).toDouble(), (j['height'] as num).toDouble()),
      kmPerPixel = j['kmPerPixel'],
      places = [for (final p in j['places']) Place(p)],
      lanes = [for (final l in j['lanes']) Lane(l)],
      fleetAt = _offset(j['fleet']['at']),
      fleetHeading = (j['fleet']['heading'] as num) * math.pi / 180;

  static Future<Theater> load(String id) async => Theater(jsonDecode(await rootBundle.loadString('assets/theater/$id.json')));

  final String name, image;
  final Size size;
  final double kmPerPixel, fleetHeading;
  final List<Place> places;
  final List<Lane> lanes;
  final Offset fleetAt;
}

Offset _offset(List<dynamic> p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble());
