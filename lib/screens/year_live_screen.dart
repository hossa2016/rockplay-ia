import 'package:flutter/material.dart';

import '../services/concert_night.dart';
import '../services/stats_service.dart';
import '../theme/app_theme.dart';
import '../widgets/card_share.dart';

/// «Tu año en vivo»: los conciertos del año (pasaporte), los puntos de la
/// quiniela y lo que más escuchaste, en una tarjeta para compartir.
class YearLiveScreen extends StatefulWidget {
  const YearLiveScreen({super.key});

  @override
  State<YearLiveScreen> createState() => _YearLiveScreenState();
}

class _YearLiveScreenState extends State<YearLiveScreen> {
  final int _year = DateTime.now().year;
  List<Stamp>? _stamps;
  List<CountItem> _top = const [];
  int _plays = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await ConcertNight.passport();
    final mine = all.where((s) => s.date.startsWith('$_year')).toList();
    final start = DateTime(_year);
    final days = DateTime.now().difference(start).inDays + 1;
    final plays = await StatsService.instance.plays(days: days);
    if (!mounted) return;
    setState(() {
      _stamps = mine;
      _top = StatsService.topArtists(plays, n: 5);
      _plays = plays.length;
    });
  }

  int get _points =>
      (_stamps ?? const <Stamp>[]).where((s) => s.points > 0).fold(0, (a, s) => a + s.points);

  List<String> get _cities =>
      {for (final s in _stamps ?? const <Stamp>[]) if (s.city.isNotEmpty) s.city}.toList();

  void _share() {
    final st = _stamps ?? const <Stamp>[];
    showCardShare(context,
        kicker: 'MI AÑO EN VIVO · $_year',
        title: '${st.length} ${st.length == 1 ? 'concierto' : 'conciertos'}',
        lines: [
          for (final s in st.take(6)) '• ${s.band}${s.city.isEmpty ? '' : ' · ${s.city}'}',
          if (st.length > 6) '…y ${st.length - 6} más',
          if (_points > 0) 'Puntos de quiniela: $_points',
          if (_top.isNotEmpty) 'Lo que más sonó: ${_top.take(3).map((c) => c.name).join(', ')}',
        ],
        text: 'Mi $_year en vivo según RockPlay IA: ${st.length} conciertos'
            '${_top.isEmpty ? '' : ' y en repetición ${_top.first.name}'}.');
  }

  @override
  Widget build(BuildContext context) {
    final st = _stamps;
    return Scaffold(
      appBar: AppBar(title: Text('Tu $_year en vivo')),
      body: st == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(20), children: [
              Text('${st.length}',
                  style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, height: 1)),
              Text(st.length == 1 ? 'concierto este año' : 'conciertos este año',
                  style: TextStyle(color: context.palette.textDim, fontSize: 16)),
              const SizedBox(height: 16),
              if (st.isEmpty)
                Text(
                    'Todavía no hay sellos este año. Después de un concierto, en Prepárate toca «Fui» para ponerle el sello a tu pasaporte.',
                    style: TextStyle(color: context.palette.textDim, height: 1.4)),
              for (final s in st)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.confirmation_number_outlined),
                  title: Text(s.band, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([s.date, if (s.venue.isNotEmpty) s.venue, if (s.city.isNotEmpty) s.city].join(' · '),
                      style: TextStyle(color: context.palette.textDim)),
                  trailing: s.points > 0 ? Text('${s.points} pts') : null,
                ),
              const SizedBox(height: 12),
              if (_cities.length > 1) Text('Ciudades: ${_cities.join(', ')}'),
              if (_points > 0) Text('Puntos de quiniela: $_points'),
              if (_top.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Lo que más escuchaste', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                for (var i = 0; i < _top.length; i++)
                  Text('${i + 1}. ${_top[i].name} · ${_top[i].count} veces'),
                Text('$_plays canciones en el año',
                    style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _share,
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Compartir mi año'),
              ),
            ]),
    );
  }
}
