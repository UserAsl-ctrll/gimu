import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../world/bases.dart';
import '../world/world.dart';
import 'icons.dart';
import 'people.dart';
import 'sheets.dart';
import 'theme.dart';
import 'world_screen.dart';

extension Look on ShipClass {
  /// Ilustración del barco en la mar (`art/hero.py`).
  String get heroImage => 'assets/art/$id.webp';
}

extension Who on Ship {
  bool get friend => side == Side.auria && warship;
}

extension Foe on Side {
  bool get isFoe => this == Side.vorn;
}

Widget _wide(Widget child) => Pad(top: 14, SizedBox(width: double.infinity, child: child));
Text _p(String s) => Text(s, style: T.body.copyWith(color: C.foam.withValues(alpha: 0.88)));

// --------------------------------------------------------------------- tu barco

/// Tu barco: cómo está, quién lo manda y qué sabe hacer. Lo demás, en «Más».
class ShipCard extends StatelessWidget {
  const ShipCard(this.screen, this.s, {super.key});
  final WorldScreenState screen;
  final Ship s;

  static const _icons = {
    ShipSystem.propulsion: I.gears,
    ShipSystem.sensors: I.radar,
    ShipSystem.weapons: I.gun,
    ShipSystem.deck: I.takeoff,
  };

  @override
  Widget build(BuildContext context) {
    final o = s.officer!, c = s.cls, w = screen.world;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Hero2(c.heroImage, s.name, c.type, align: const Alignment(0.2, -0.1)),
        if (o.offer.isNotEmpty) ...[
          Pad(
            Row(
              children: [
                Face(o.name, size: 56, edge: C.gold),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${o.name} sube a nivel ${o.level}', style: T.strong.copyWith(fontSize: 20)),
                      Text('Elige qué aprende', style: T.label.copyWith(color: C.gold)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Pad(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, p) in o.offer.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: _perk(o, p))],
                ],
              ),
            ),
          ),
        ],
        Pad(Meter(I.guard, 'Casco', s.health, '${(s.health * 100).round()} %')),
        if (c.asm > 0) Pad(top: 0, Meter(I.missile, 'Antibuque', s.asm / c.asm, '${s.asm}', color: C.own, parts: math.min(c.asm, 12))),
        Pad(top: 0, Meter(I.salvo, 'Antiaéreo', s.sam / c.sam, '${s.sam}', color: C.own)),
        if (c.jets > 0) Pad(top: 0, Meter(I.jet, 'Cazas', s.jets / c.jets, '${s.jets}', color: C.own, parts: c.jets)),
        for (final MapEntry(:key, :value) in s.systems.entries)
          if (value < 0.95 && !(key == ShipSystem.deck && c.helis + c.jets == 0))
            Pad(top: 0, Meter(_icons[key]!, key.label, value, '${(value * 100).round()} %')),
        if (o.offer.isEmpty)
          Pad(
            Plate(
              metal: Metal.well,
              cut: 11,
              padding: const EdgeInsets.all(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Face(o.name, size: 74),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.name, style: T.strong.copyWith(fontSize: 20)),
                        const SizedBox(height: 3),
                        Stars(o.level),
                        const SizedBox(height: 7),
                        Bar(o.progress, color: C.gold, height: 6),
                        const SizedBox(height: 9),
                        for (final p in o.perks)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(p.icon, size: 19, color: C.gold),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(p.effect, style: T.label.copyWith(color: C.foam, fontSize: 15.5)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        Pad(
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              Fact(I.sinking, '${s.kills} hundidos'),
              Fact(I.blast, '${s.intercepts} derribados'),
              Fact(I.fire, '${s.hitsTaken} impactos', tint: C.bad),
            ],
          ),
        ),
        if (s.squad.ships.length > 1)
          _wide(Btn('Formar grupo propio', icon: I.split, dense: true, onTap: () => screen.act(() => screen.desk.hand = w.detach(s)))),
        More('Historia y datos del barco', [
          for (final view in [c.sideImage, c.topImage])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Image.asset(view, width: double.infinity, fit: BoxFit.fitWidth, filterQuality: FilterQuality.medium),
            ),
          _p(c.history),
          const SizedBox(height: 10),
          for (final l in s.log.reversed.take(5)) Text(l, style: T.label),
          const SizedBox(height: 6),
          Text(
            '${c.length.round()} m de eslora, ${thousands(c.displacement)} t, ${(c.speed * 1.944).round()} nudos, ${thousands(c.crew)} tripulantes, en servicio desde ${c.year}.',
            style: T.label,
          ),
          const SizedBox(height: 10),
          Fact(I.check, 'A favor', tint: C.good),
          _p(c.strength),
          const SizedBox(height: 6),
          Fact(I.warning, 'En contra', tint: C.bad),
          _p(c.weakness),
        ]),
      ],
    );
  }

  Widget _perk(Officer o, Perk p) => Press(
    label: p.label,
    onTap: () => screen.learn(o, p),
    builder: (d) => Padding(
      padding: EdgeInsets.only(top: d * 3),
      child: Plate(
        metal: Metal.steel,
        lip: 5 - d * 3,
        edge: C.gold,
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
        child: Column(
          children: [
            Icon(p.icon, color: C.gold, size: 54),
            const SizedBox(height: 9),
            Text(p.label, textAlign: TextAlign.center, style: T.strong.copyWith(fontSize: 20)),
            const SizedBox(height: 5),
            Text(
              p.effect,
              textAlign: TextAlign.center,
              style: T.label.copyWith(color: C.good, fontSize: 16),
            ),
          ],
        ),
      ),
    ),
  );
}

// --------------------------------------------------------------------- los demás

class NeutralCard extends StatelessWidget {
  const NeutralCard(this.s, {super.key});
  final Ship s;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Hero2(s.cls.heroImage, s.name, '${s.cls.type}, bandera neutral', ink: C.civil, height: 150),
      Pad(
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            if (s.cargo.isNotEmpty) Fact(I.crate, s.cargo),
            Fact(I.speed, '${(s.speed * 1.944).round()} nudos'),
            Fact(I.people, '${s.cls.crew}'),
          ],
        ),
      ),
    ],
  );
}

class ConvoyCard extends StatelessWidget {
  const ConvoyCard(this.screen, this.q, {super.key});
  final WorldScreenState screen;
  final Squad q;

  @override
  Widget build(BuildContext context) {
    final hand = screen.desk.hand;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Hero2(
          q.ships.first.cls.heroImage,
          q.name,
          q.duty == Duty.hold ? 'Espera escolta en Fuyaira' : screen.world.describe(q),
          height: 150,
        ),
        for (final s in q.ships) Pad(top: 6, Meter(I.convoy, s.name, s.health, '${(s.health * 100).round()} %')),
        if (hand != null)
          _wide(
            Btn(
              'Dar escolta',
              sub: hand.name,
              icon: I.guard,
              metal: Metal.gold,
              onTap: () => screen.command(hand, Duty.escort, ward: q),
            ),
          ),
      ],
    );
  }
}

/// Un grupo de Vorn: qué es, qué pasaría, y el botón. Cabe en un tercio de pantalla.
class ContactCard extends StatelessWidget {
  const ContactCard(this.screen, this.q, {super.key});
  final WorldScreenState screen;
  final Squad q;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand, seen = w.whereabouts(Side.auria, q);
    if (seen == null) return const SizedBox();
    final (at, t) = seen;
    final known = [
      for (final s in q.ships)
        if (w.trackOf(Side.auria, s)?.identified ?? false) s,
    ];
    final war = known.where((s) => s.warship).toList(), lead = known.firstOrNull;
    final from = hand?.pos.dist(at), range = war.isEmpty ? 0.0 : war.map((s) => s.cls.asmRange).reduce(math.max);
    final theirs = known.fold(0.0, (a, s) => a + (s.warship ? s.hull * 0.4 + s.asm * 9 + s.sam * 1.5 : 0));
    final (word, ink) = odds(hand?.strength ?? 0, theirs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lead != null)
          Hero2(
            lead.cls.heroImage,
            q.name,
            [for (final s in known) s.cls.type.split(' ').first.toLowerCase()].join(', '),
            ink: C.foe,
            height: 148,
            align: const Alignment(0.2, 0),
          )
        else
          Pad(
            top: 18,
            Row(
              children: [
                const Plate(
                  edge: C.doubt,
                  child: SizedBox(width: 64, height: 64, child: Icon(I.ear, color: C.doubt, size: 40)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Contacto sin identificar', style: T.h2),
                      Text('Acércate o manda el helicóptero', style: T.label.copyWith(color: C.doubt)),
                    ],
                  ),
                ),
                const SizedBox(width: 44),
              ],
            ),
          ),
        Pad(
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              if (from != null) Fact(I.route, '${(from / Scale.perKm).round()} km', tint: C.mute),
              Fact(
                t.firm ? I.spy : I.hourglass,
                t.firm ? 'A la vista' : (t.age == 0 ? 'Se oye su radar' : 'Hace ${span(t.age / Scale.hour)}'),
                tint: t.firm ? C.good : C.doubt,
              ),
              if (range > 0) Fact(I.missile, 'Alcanza ${(range / Scale.perKm).round()} km', tint: C.foe),
              if (war.isEmpty && lead != null) Fact(I.crate, lead.cargo),
            ],
          ),
        ),
        if (hand != null && war.isNotEmpty)
          Pad(
            Column(
              children: [
                Row(
                  children: [
                    Text(hand.name, style: T.strong.copyWith(color: C.own)),
                    Expanded(
                      child: Text(
                        word,
                        textAlign: TextAlign.center,
                        style: T.strong.copyWith(color: ink, fontSize: 20),
                      ),
                    ),
                    Text('Vorn', style: T.strong.copyWith(color: C.foe)),
                  ],
                ),
                const SizedBox(height: 5),
                _Versus(hand.strength / math.max(hand.strength + theirs, 1)),
              ],
            ),
          )
        else if (war.isEmpty && lead != null)
          Pad(_p('Sin escolta se rinde al abordarlo, y la carga es tuya.')),
        if (hand != null)
          Pad(
            top: 14,
            Row(
              children: [
                Expanded(
                  child: Btn(
                    war.isEmpty && lead != null ? 'Apresar' : 'Atacar',
                    icon: I.swords,
                    metal: Metal.red,
                    onTap: () => screen.command(hand, Duty.attack, prey: q),
                  ),
                ),
                const SizedBox(width: 10),
                Knob('Ver en el mapa', icon: I.spy, size: 50, onTap: () => screen.lookAt(at, close: true)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Cómo pinta un encuentro, en una palabra.
(String, Color) odds(double mine, double theirs) {
  final k = mine / math.max(theirs, 1);
  return k > 2.4
      ? ('Superioridad', C.good)
      : k > 1.4
      ? ('Ventaja', C.good)
      : k > 0.85
      ? ('Igualado', C.warn)
      : ('Peligro', C.bad);
}

/// Dos fuerzas empujándose en una sola barra.
class _Versus extends StatelessWidget {
  const _Versus(this.share);
  final double share;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 14,
    child: Row(
      children: [
        Expanded(
          flex: (share * 1000).round().clamp(1, 999),
          child: const Bar(1, color: C.own, height: 14),
        ),
        Container(width: 3, color: C.foam),
        Expanded(
          flex: ((1 - share) * 1000).round().clamp(1, 999),
          child: const Bar(1, color: C.foe, height: 14),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------- puertos

class BaseCard extends StatelessWidget {
  const BaseCard(this.screen, this.b, {super.key});
  final WorldScreenState screen;
  final Base b;

  static const _icons = {SiteKind.battery: I.battery, SiteKind.radar: I.radar, SiteKind.depot: I.ammo, SiteKind.port: I.dock};

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand, id = b.def.id, r = w.map.regions[id]!;
    final docked = [
      for (final q in w.mine)
        if (q.docked && q.ships.first.berth == id) ...q.ships,
    ];
    final sites = w.sites.where((s) => s.base == id && s.kind != SiteKind.port).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Hero2(
          r.card,
          b.def.name,
          '${b.def.kind}. ${b.owner.label}',
          ink: ownerColor(b.owner),
          height: 160,
          align: Alignment(0, ((b.pos.y - r.min.y) / (r.max.y - r.min.y) * 2 - 1).clamp(-1.0, 1.0)),
        ),
        Pad(_p(b.def.value)),
        if (id == 'dubai')
          Pad(
            Meter(
              I.grain,
              'Víveres',
              w.reserves / World.maxReserves,
              '${w.reserves.toStringAsFixed(1).replaceAll('.', ',')} d',
              color: C.gold,
            ),
          ),
        if (b.owner == Owner.vorn) ...[
          Pad(
            Row(
              children: [
                for (final (i, s) in sites.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Plate(
                      metal: Metal.well,
                      cut: 8,
                      edge: s.alive ? C.foe.withValues(alpha: 0.6) : null,
                      padding: const EdgeInsets.fromLTRB(8, 9, 8, 9),
                      child: Opacity(
                        opacity: s.alive ? 1 : 0.45,
                        child: Column(
                          children: [
                            Icon(s.alive ? _icons[s.kind] : I.cross, color: s.alive ? C.foe : C.mute, size: 30),
                            const SizedBox(height: 5),
                            FittedBox(child: Text(s.kind.label.split(' ').first, style: T.strong.copyWith(fontSize: 16))),
                            const SizedBox(height: 5),
                            Bar(s.health, color: C.foe, height: 6),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Pad(top: 10, Meter(I.crate, 'Suministro', b.supply / 100, '${b.supply.round()} %', color: C.gold)),
          if (hand != null)
            _wide(
              Btn(
                w.defences(id) == 0 ? 'Desembarcar' : 'Asaltar ${b.def.name}',
                sub: hand.name,
                icon: I.flag,
                metal: Metal.red,
                onTap: () => screen.command(hand, Duty.assault, base: id),
              ),
            ),
        ],
        if (b.open) ...[
          if (docked.isNotEmpty) ...[
            const Heading('En el muelle', icon: I.repair),
            for (final s in docked)
              () {
                final want = World.wants(s);
                return Pad(
                  top: 6,
                  Meter(
                    I.fleet,
                    s.name,
                    1 - want,
                    want < 0.02 ? 'Listo' : '${((1 - want) * 100).round()} %',
                    color: want < 0.02 ? C.good : C.gold,
                  ),
                );
              }(),
          ],
          if (hand != null && !hand.docked)
            _wide(
              Btn(
                'Amarrar aquí',
                sub: hand.name,
                icon: I.anchor,
                metal: Metal.gold,
                onTap: () => screen.command(hand, Duty.dock, base: id),
              ),
            ),
          Heading(
            'Alistar',
            icon: I.fleet,
            trailing: Text('${w.fleetShips.length} de ${w.fleetLimit} barcos', style: T.label),
          ),
          Pad(
            top: 10,
            Row(
              children: [
                for (final (i, MapEntry(key: cls, value: price)) in World.prices.entries.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _buy(w, shipClass(cls), price, id)),
                ],
              ],
            ),
          ),
        ],
        More('Su historia', [_p(b.def.history)]),
      ],
    );
  }

  Widget _buy(World w, ShipClass c, int price, String base) {
    final can = w.canCommission(c.id), full = w.fleetShips.length >= w.fleetLimit;
    return Press(
      label: 'Alistar ${c.type}, $price suministros',
      onTap: can ? () => screen.act(() => w.commission(c.id, base)) : null,
      builder: (d) => Plate(
        metal: can ? Metal.steel : Metal.well,
        lip: can ? 4 - d * 3 : 0,
        child: Column(
          children: [
            Opacity(
              opacity: can ? 1 : 0.5,
              child: Image.asset(c.heroImage, height: 82, width: double.infinity, fit: BoxFit.cover),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: Column(
                children: [
                  FittedBox(child: Text(c.type.split(' ').first, style: T.strong.copyWith(fontSize: 20))),
                  const SizedBox(height: 4),
                  full
                      ? Text('Te falta empleo', style: T.label.copyWith(color: C.warn))
                      : Fact(I.crate, '$price', size: 19, color: can ? C.foam : C.bad),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color ownerColor(Owner o) => switch (o) {
  Owner.auria => C.own,
  Owner.vorn => C.foe,
  Owner.siege => C.gold,
};
