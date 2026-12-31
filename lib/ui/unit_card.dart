import 'package:material_ui/material_ui.dart';

import '../campaign/campaign.dart';
import '../sim/battle.dart';
import '../sim/specs.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'ship_plate.dart';
import 'theme.dart';

/// Órdenes que la ficha pide a la pantalla de combate.
abstract interface class CardHost {
  Battle get battle;
  Campaign get campaign;
  void changed();
  void aim(Ship from, FlightTask task);
  void openCard();
  void closeCard();

  /// Lleva los barcos elegidos a distancia de tiro de [at].
  void approach(V2 at);
}

/// Ficha de la unidad seleccionada: plano, estado, órdenes e historia.
class UnitCard extends StatefulWidget {
  const UnitCard(this.unit, this.host, {super.key});
  final Unit unit;
  final CardHost host;

  @override
  State<UnitCard> createState() => _UnitCardState();
}

class _UnitCardState extends State<UnitCard> {
  int _tab = 0;
  final Map<Ship, int> _salvo = {};

  Battle get b => widget.host.battle;
  bool get _narrow => MediaQuery.sizeOf(context).width < 760;

  void _do(VoidCallback f) {
    f();
    widget.host.changed();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: C.paper,
    child: switch (widget.unit) {
      final Site s => _site(s),
      final Ship s when s.side == Side.auria => _own(s),
      final Ship s => _enemy(s),
      _ => const SizedBox(),
    },
  );

  Widget _head(String title, String sub, {Color color = C.ink}) => Container(
    color: color,
    padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: T.h2.copyWith(color: C.foam)),
              Text(sub, style: T.label.copyWith(color: C.foam.withValues(alpha: 0.8), fontSize: 15)),
            ],
          ),
        ),
        IconButton(
          onPressed: widget.host.closeCard,
          icon: const Icon(Icons.close, color: C.foam),
          tooltip: 'Cerrar ficha',
        ),
      ],
    ),
  );

  Widget _tabs(List<String> names) => Row(
    children: [
      for (final (i, n) in names.indexed)
        Expanded(
          child: InkWell(
            onTap: () => setState(() => _tab = i),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _tab == i ? C.paper : C.paperDark,
                border: Border(bottom: BorderSide(color: _tab == i ? C.red : C.paperDark, width: 3)),
              ),
              child: Text(n, style: T.strong.copyWith(color: _tab == i ? C.ink : C.inkSoft)),
            ),
          ),
        ),
    ],
  );

  Widget _stat(String label, double v, Color c) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label ${(v * 100).round()} %', style: T.label.copyWith(color: C.ink, fontSize: 15)),
        const SizedBox(height: 3),
        Bar(v, color: c),
      ],
    ),
  );

  Widget _pad(Widget w) => Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 18), child: w);

  // --------------------------------------------------------------- barco propio

  Widget _own(Ship s) {
    final f = widget.host.campaign.fleet.where((f) => f.id == s.id).firstOrNull;
    return Column(
      children: [
        _head(s.name, '${s.cls.type}, ${s.cls.inText}'),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              ShipPlate(s.cls, systems: s.systems, compact: _narrow),
              _tabs(const ['Órdenes', 'Barco', 'Historia']),
              _pad(switch (_tab) {
                0 => _orders(s),
                1 => ClassFacts(s.cls),
                _ => ShipStory(s.cls, f),
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _orders(Ship s) {
    if (!s.alive) return Text('Hundido. Los botes salvavidas están en el agua.', style: T.body.copyWith(color: C.ink));
    final carrier = s.cls.jets > 0;
    final wantsLanding = carrier && b.port != null && b.objectives.any((o) => o.label.startsWith('Desembarcar'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _stat('Casco', s.health, healthColor(s.health)),
            const SizedBox(width: 12),
            _stat('Fuego', s.fire, C.red),
            const SizedBox(width: 12),
            _stat('Agua', s.flood, const Color(0xFF2F6F93)),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          [
            if (s.cls.asm > 0) '${s.asm} antibuque',
            '${s.sam} antiaéreos',
            if (carrier) '${s.jets} cazas listos',
            if (b.rearming(s) > 0) '${b.rearming(s)} rearmándose',
          ].join('   '),
          style: T.strong.copyWith(color: C.ink),
        ),
        const SizedBox(height: 12),
        if (wantsLanding) ...[
          Btn(
            b.landingOrdered ? 'Desembarcando: ${(b.landing / Battle.landingTime * 100).round()} %' : 'Desembarcar',
            sub: b.landingOrdered ? 'No te alejes del puerto' : (b.cannotLand ?? 'Tropas listas'),
            icon: Icons.anchor,
            onPaper: true,
            filled: true,
            color: C.red,
            onTap: b.cannotLand == null && !b.landingOrdered ? () => _do(() => b.landingOrdered = true) : null,
          ),
          const SizedBox(height: 8),
        ],
        Btn(
          s.radarOn ? 'Radar encendido' : 'Radar en silencio',
          sub: s.radarOn ? 'Ves a ${km(s.radarRange)}. Te oyen a ${km(s.cls.radar * 1.6)}' : 'Solo ves lo cercano. No delatas tu posición',
          icon: Icons.radar,
          onPaper: true,
          filled: s.radarOn,
          onTap: () => _do(() => b.setRadar(s, !s.radarOn)),
        ),
        const SizedBox(height: 8),
        if (carrier) ...[
          _air(s, FlightTask.patrol, 'Patrulla aérea', 'Explora y derriba misiles. Toca después el mapa', Icons.flight),
          const SizedBox(height: 8),
        ],
        if (s.cls.helis > 0) ...[
          _air(s, FlightTask.scout, 'Helicóptero', 'Explora sin emitir. Toca después el mapa', Icons.explore_outlined),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: Btn(
                'Señuelos: ${s.decoys}',
                onPaper: true,
                onTap: s.decoys > 0 && s.decoyT <= 0 ? () => _do(() => b.useDecoys(s)) : null,
              ),
            ),
            if (s.cls.gunRange > 0) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Btn(s.holdFire ? 'Cañón: quieto' : 'Cañón: libre', onPaper: true, onTap: () => _do(() => s.holdFire = !s.holdFire)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        Text('Control de averías', style: T.strong.copyWith(color: C.ink)),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final d in DamageControl.values) ...[
              if (d.index > 0) const SizedBox(width: 6),
              Expanded(
                child: Btn(d.label, dense: true, onPaper: true, filled: s.focus == d, onTap: () => _do(() => s.focus = d)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        for (final k in ShipSystem.values)
          if (s.sys(k) < 0.99 && (k != ShipSystem.deck || s.cls.helis > 0))
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(k.label, style: T.label.copyWith(color: C.ink)),
                  ),
                  Expanded(child: Bar(s.sys(k), color: healthColor(s.sys(k)))),
                ],
              ),
            ),
      ],
    );
  }

  Widget _air(Ship s, FlightTask t, String label, String sub, IconData icon) {
    final no = b.cannotLaunch(s, t);
    return Btn(label, sub: no ?? sub, icon: icon, onPaper: true, onTap: no == null ? () => widget.host.aim(s, t) : null);
  }

  // ------------------------------------------------------------------- enemigos

  Widget _enemy(Ship s) {
    final t = b.trackOf(Side.auria, s);
    final known = !s.alive || (t?.identified ?? false);
    final sub = !s.alive
        ? 'Fuera de combate'
        : switch (t) {
            null => 'Contacto perdido',
            Track(firm: true) => '${s.cls.name}, blanco fijado',
            Track(age: > 0) => 'Última posición conocida',
            _ => 'Solo se oye su radar: posición aproximada',
          };
    return Column(
      children: [
        _head(known ? s.cls.type : 'Contacto sin identificar', sub, color: C.red),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              ShipPlate(s.cls, compact: _narrow, unknown: !known, systems: s.alive && known && (t?.firm ?? false) ? s.systems : null),
              if (known) _tabs(const ['Atacar', 'Barco', 'Historia']),
              _pad(
                !known || _tab == 0 ? _attack(s, known && (t?.firm ?? false)) : (_tab == 1 ? ClassFacts(s.cls) : ShipStory(s.cls, null)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _site(Site s) => Column(
    children: [
      _head(s.name, s.kind.label, color: s.kind == SiteKind.port ? C.inkSoft : C.red),
      Expanded(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _pad(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.kind.info, style: T.body.copyWith(color: C.ink)),
                  const SizedBox(height: 12),
                  _attack(s, true),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _attack(Unit t, bool showHealth) {
    if (!t.alive) return Text('Objetivo destruido.', style: T.body.copyWith(color: C.ink));
    final shooters = b.fleet(Side.auria).where((s) => s.cls.asm > 0).toList();
    int n(Ship s) => (_salvo[s] ?? Battle.usual(t)).clamp(0, s.asm < s.cls.salvo ? s.asm : s.cls.salvo);
    final ready = {
      for (final s in shooters)
        if (b.cannotFire(s, t) == null && n(s) > 0) s: n(s),
    };
    final total = ready.values.fold(0, (a, v) => a + v);
    final carrier = b.flagship;
    final noAir = carrier == null ? null : b.cannotLaunch(carrier, FlightTask.strike);
    final civil = t is Site && t.kind == SiteKind.port;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHealth) ...[
          Row(children: [_stat('Resistencia', t.health, healthColor(t.health))]),
          const SizedBox(height: 12),
        ],
        for (final s in shooters)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: T.strong.copyWith(color: C.ink)),
                      Text(b.cannotFire(s, t) ?? 'Quedan ${s.asm} misiles', style: T.small.copyWith(color: C.inkSoft)),
                    ],
                  ),
                ),
                Btn(
                  '',
                  icon: Icons.remove,
                  dense: true,
                  onPaper: true,
                  onTap: n(s) > 0 ? () => setState(() => _salvo[s] = n(s) - 1) : null,
                ),
                SizedBox(
                  width: 34,
                  child: Text(
                    '${n(s)}',
                    textAlign: TextAlign.center,
                    style: T.h2.copyWith(color: C.ink),
                  ),
                ),
                Btn(
                  '',
                  icon: Icons.add,
                  dense: true,
                  onPaper: true,
                  onTap: n(s) < s.cls.salvo && n(s) < s.asm ? () => setState(() => _salvo[s] = n(s) + 1) : null,
                ),
              ],
            ),
          ),
        Btn(
          total == 0 ? 'Nadie puede disparar' : 'Disparar $total ${total == 1 ? 'misil' : 'misiles'}',
          sub: ready.length > 1 ? 'Llegarán todos a la vez' : null,
          onPaper: true,
          filled: true,
          color: C.red,
          onTap: total == 0 ? null : () => _do(() => b.fireTogether(t, ready)),
        ),
        if (carrier != null) ...[
          const SizedBox(height: 8),
          Btn(
            'Ataque aéreo',
            sub: noAir ?? 'Dos cazas, cuatro misiles',
            icon: Icons.flight,
            onPaper: true,
            onTap: noAir == null && (t is Site || b.trackOf(Side.auria, t) != null)
                ? () => _do(() => b.launch(carrier, FlightTask.strike, b.trackOf(Side.auria, t)?.pos ?? t.pos, target: t))
                : null,
          ),
        ],
        if (civil) ...[
          const SizedBox(height: 10),
          Text(
            'Hay civiles. Disparar aquí tendrá consecuencias en la campaña.',
            style: T.small.copyWith(color: C.red, fontWeight: FontWeight.w600),
          ),
        ],
      ],
    );
  }
}

/// Historia de la clase, su comandante y lo que este casco ha vivido contigo.
class ShipStory extends StatelessWidget {
  const ShipStory(this.cls, this.ship, {super.key});
  final ShipClass cls;
  final FleetShip? ship;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(cls.history, style: T.body.copyWith(color: C.ink, fontSize: 15)),
      if (ship case final f?) ...[
        const SizedBox(height: 14),
        Text(f.captain, style: T.strong.copyWith(color: C.ink)),
        Text('${f.trait.label}. ${f.trait.effect}', style: T.small.copyWith(color: C.inkSoft)),
        const SizedBox(height: 14),
        Text('Diario de a bordo', style: T.strong.copyWith(color: C.ink)),
        if (f.log.isEmpty) Text('Todavía en blanco. Lo escribes tú.', style: T.small.copyWith(color: C.inkSoft)),
        for (final l in f.log)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l, style: T.small.copyWith(color: C.ink)),
          ),
      ],
    ],
  );
}
