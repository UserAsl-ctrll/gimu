import 'package:material_ui/material_ui.dart';

import '../sim/battle.dart';
import '../sim/specs.dart';
import '../sim/units.dart';
import 'coach.dart';
import 'hud.dart';
import 'theme.dart';
import 'unit_card.dart';

/// Ficha rápida de móvil: quién es y lo que puede hacer ya, al alcance del pulgar.
class QuickCard extends StatelessWidget {
  const QuickCard(this.unit, this.host, {super.key, this.fireKey});
  final Unit unit;
  final CardHost host;

  /// Para que el tutorial señale el botón de disparar.
  final Key? fireKey;

  Battle get b => host.battle;

  VoidCallback _do(VoidCallback f) => () {
    f();
    host.changed();
  };

  /// Distancia y demora desde vuestro barco más cercano.
  String _range(Unit u) {
    final at = b.trackOf(Side.auria, u)?.pos ?? u.pos;
    final own = b.fleet(Side.auria).toList()..sort((x, y) => x.pos.dist(at).compareTo(y.pos.dist(at)));
    return own.isEmpty ? '' : 'A ${km(own.first.pos.dist(at))}, demora ${bearing((at - own.first.pos).angle)}';
  }

  @override
  Widget build(BuildContext context) {
    final u = unit, own = u is Ship && u.side == Side.auria;
    final track = u is Ship && !own ? b.trackOf(Side.auria, u) : null;
    final (title, sub) = switch (u) {
      Ship() when own => (
        u.name,
        [
          '${u.speed.round()} nudos, rumbo ${bearing(u.heading)}',
          if (u.cls.asm > 0) '${u.asm} antibuque',
          '${u.sam} antiaéreos',
          if (u.cls.jets > 0) '${u.jets} cazas',
        ].join('. '),
      ),
      Ship() => (
        track?.identified ?? !u.alive ? u.cls.type : 'Contacto sin identificar',
        !u.alive
            ? 'Fuera de combate'
            : track == null
            ? 'Contacto perdido'
            : track.firm
            ? '${_range(u)}. ${u.speed.round()} nudos, rumbo ${bearing(u.heading)}'
            : '${_range(u)}, posición aproximada',
      ),
      Site() => (u.name, u.kind == SiteKind.port ? 'Hay civiles. Atacarlo tendrá consecuencias' : u.kind.label),
      _ => (u.name, ''),
    };
    return DecoratedBox(
      decoration: sheetBox,
      child: SafeArea(
        top: false,
        child: SheetGrip(
          onUp: host.openCard,
          onDown: host.closeCard,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: T.h2.copyWith(color: own ? C.foam : const Color(0xFFE0A398)),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            sub,
                            style: T.label.copyWith(color: C.foam, fontSize: 15),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: host.openCard,
                      style: TextButton.styleFrom(minimumSize: const Size(60, 48)),
                      child: Text('Ficha', style: T.strong.copyWith(color: C.gold)),
                    ),
                    IconButton(
                      onPressed: host.closeCard,
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      icon: const Icon(Icons.close, color: C.foam),
                      tooltip: 'Cerrar ficha',
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (u.alive) TileRow(own ? _own(u) : _attack(u)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _own(Ship s) {
    final carrier = s.cls.jets > 0;
    final landing = carrier && b.port != null && b.objectives.any((o) => o.label.startsWith('Desembarcar'));
    Widget air(FlightTask t, String label, IconData icon) {
      final no = b.cannotLaunch(s, t);
      return ActionTile(label, icon: icon, sub: no ?? 'explorar', onTap: no == null ? () => host.aim(s, t) : null);
    }

    return [
      if (s.dest != null || s.prey != null) ActionTile('Parar', icon: Icons.stop, sub: 'máquinas', onTap: _do(() => b.stop(s))),
      ActionTile(
        'Radar',
        icon: Icons.radar,
        sub: s.radarOn ? 'encendido' : 'en silencio',
        on: s.radarOn,
        onTap: _do(() => b.setRadar(s, !s.radarOn)),
      ),
      if (carrier) air(FlightTask.patrol, 'Patrulla', Icons.flight),
      if (s.cls.helis > 0) air(FlightTask.scout, 'Helicóptero', Icons.explore_outlined),
      ActionTile(
        'Señuelos',
        icon: Icons.blur_on,
        sub: 'quedan ${s.decoys}',
        onTap: s.decoys > 0 && s.decoyT <= 0 ? _do(() => b.useDecoys(s)) : null,
      ),
      if (landing)
        ActionTile(
          b.landingOrdered ? '${(b.landing / Battle.landingTime * 100).round()} %' : 'Desembarcar',
          icon: Icons.anchor,
          sub: b.landingOrdered ? 'desembarcando' : b.cannotLand ?? 'tropas listas',
          color: C.vorn,
          filled: true,
          onTap: b.cannotLand == null && !b.landingOrdered ? _do(() => b.landingOrdered = true) : null,
        ),
    ];
  }

  List<Widget> _attack(Unit t) {
    final hunting = b.fleet(Side.auria).any((s) => s.prey == t);
    final salvo = b.volley(t), total = salvo.values.fold(0, (a, v) => a + v);
    final shooters = b.fleet(Side.auria).where((s) => s.cls.asm > 0);
    final carrier = b.flagship, no = carrier == null ? null : b.cannotLaunch(carrier, FlightTask.strike);
    final at = b.trackOf(Side.auria, t)?.pos ?? (t is Site ? t.pos : null);
    return [
      ActionTile(
        total == 0 ? 'Disparar' : 'Disparar $total',
        key: fireKey,
        icon: Icons.rocket_launch,
        sub: total == 0
            ? shooters.map((s) => b.cannotFire(s, t)).nonNulls.firstOrNull ?? 'sin misiles'
            : (salvo.length > 1 ? 'llegan juntos' : 'misiles'),
        color: C.vorn,
        filled: true,
        onTap: total == 0 ? null : _do(() => b.fireTogether(t, salvo)),
      ),
      if (carrier != null)
        ActionTile(
          'Ataque aéreo',
          icon: Icons.flight,
          sub: no ?? '2 cazas, 4 misiles',
          onTap: no == null && at != null ? _do(() => b.launch(carrier, FlightTask.strike, at, target: t)) : null,
        ),
      ActionTile(
        'Atacar',
        icon: Icons.gps_fixed,
        sub: hunting ? 'orden en curso' : 'perseguir y batir',
        on: hunting,
        onTap: at == null ? null : () => host.engage(t),
      ),
    ];
  }
}
