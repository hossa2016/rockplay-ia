import 'package:flutter/material.dart';

import '../services/app_log.dart';
import '../services/concert_service.dart';
import '../services/live_mix.dart';
import '../services/radar_service.dart';
import '../services/playback_service.dart';
import '../services/station_voice.dart';
import '../theme/app_theme.dart';
import '../services/playback_ui.dart';
import '../widgets/player_route.dart';
import '../features/amp/amp_tuner_screen.dart';
import '../features/concerts/concerts_screen.dart';
import '../features/flyers/flyers_screen.dart';
import '../features/lessons/lessons_screen.dart';
import '../features/live/passport_screen.dart';
import '../features/pogo/pogo_screen.dart';
import '../features/prep/prep_screen.dart';
import '../features/live/record_log_screen.dart';
import 'rehearsal_sheet.dart';
import '../features/riff/riff_tree_screen.dart';
import '../features/trivia/trivia_screen.dart';
import '../features/live/year_live_screen.dart';

/// Inicio › «En vivo»: todo lo de conciertos en un solo lugar.
class LiveHubScreen extends StatelessWidget {
  const LiveHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Hub(title: 'En vivo', intro: 'Conciertos de tu ciudad, tu previa, tu quiniela y tu pasaporte.', items: [
      _HubItem(Icons.event_rounded, 'Conciertos', 'Agenda de bares y salas cerca de ti',
          () => const ConcertsScreen()),
      _HubItem(Icons.emoji_events_rounded, 'Quiniela',
          'Adivina el setlist del próximo concierto de tus bandas', null,
          action: _openQuiniela),
      _HubItem(Icons.inbox_rounded, 'Buzón de flyers',
          'Conciertos que compartiste desde otras apps', () => const FlyersScreen()),
      _HubItem(Icons.auto_awesome_rounded, 'Tu año en vivo',
          'Tus conciertos del año en una tarjeta para compartir', () => const YearLiveScreen()),
      _HubItem(Icons.badge_outlined, 'Mi pasaporte', 'Los conciertos a los que fuiste, con sellos',
          () => const PassportScreen()),
      _HubItem(Icons.record_voice_over_rounded, 'Escuchar la agenda del finde',
          'El locutor cuenta qué suena los próximos 4 días', null,
          action: (_) async => StationVoice.weekend()),
      _HubItem(Icons.mic_external_on_rounded, 'Mix solo en vivo',
          'Versiones en concierto de tus bandas', null,
          action: _playLive),
    ]);
  }
}

/// La quiniela vivía escondida en Conciertos › Previa: se abre la del
/// próximo concierto de tus bandas.
Future<void> _openQuiniela(BuildContext context) async {
  final nav = Navigator.of(context);
  final m = ScaffoldMessenger.of(context);
  Concert? next;
  try {
    final now = DateTime.now().subtract(const Duration(hours: 12));
    for (final x in await RadarService.instance.matches()) {
      final d = x.$1.date;
      if (d == null || d.isBefore(now)) continue;
      if (next == null || d.isBefore(next.date!)) next = x.$1;
    }
  } catch (e) {
    AppLog.w('hubs', e);
  }
  if (next == null) {
    m.showSnackBar(const SnackBar(
        content: Text('No hay conciertos próximos de tus bandas. '
            'Busca uno en Conciertos y ábrelo para hacer tu quiniela.')));
    await nav.push(MaterialPageRoute<void>(builder: (_) => const ConcertsScreen()));
    return;
  }
  final c = next;
  await nav.push(MaterialPageRoute<void>(
      builder: (_) => PrepScreen(band: c.band, concert: c)));
}

void _needSong(BuildContext c) =>
    ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
        content: Text('Pon una canción primero y vuelve aquí.')));

Future<void> _playLive(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  m.showSnackBar(const SnackBar(content: Text('Buscando versiones en vivo de tus bandas…')));
  final songs = await LiveMix.build();
  if (songs.isEmpty) {
    m.showSnackBar(const SnackBar(content: Text('No encontré versiones en vivo ahora. Prueba más tarde.')));
    return;
  }
  nowSource.value = 'Solo en vivo';
  await PlaybackService.instance.playQueue(songs, 0);
}

/// Inicio › «Aprender»: historia, discos y herramientas para tocar.
class LearnHubScreen extends StatelessWidget {
  const LearnHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Hub(title: 'Aprender', intro: 'Escucha la historia, completa discografías y toca tus canciones.', items: [
      _HubItem(Icons.school_rounded, 'Lecciones de historia', 'Rutas escuchables con datos narrados',
          () => const LessonsScreen()),
      _HubItem(Icons.quiz_rounded, 'Trivia del riff',
          'Riff del día, igual para todos: 15 segundos para adivinar', () => const TriviaScreen()),
      _HubItem(Icons.piano_rounded, 'Modo ensayo',
          'Con la canción que suena: tonalidad, acordes, metrónomo, bucle y velocidad', null,
          action: (c) async {
        final s = PlaybackUi.instance.song.value;
        if (s == null || s.isRadio) return _needSong(c);
        await showRehearsal(c, s);
      }),
    ]);
  }
}

/// Ajustes › «Laboratorio»: funciones experimentales que salieron de las
/// pantallas principales para que la app sea más simple. Siguen funcionando.
class LabHubScreen extends StatelessWidget {
  const LabHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Hub(title: 'Laboratorio', intro: 'Funciones experimentales. Funcionan, pero no están en las pantallas principales.', items: [
      _HubItem(Icons.groups_rounded, 'Pogo: escuchar en grupo',
          'Tus amigos ponen canciones desde su teléfono', () => const PogoScreen()),
      _HubItem(Icons.account_tree_rounded, 'Árbol del riff',
          'Las raíces y herederos del artista que suena', null, action: (c) async {
        final s = PlaybackUi.instance.song.value;
        if (s == null || s.isRadio || s.artist.isEmpty) return _needSong(c);
        await Navigator.of(c).push(
            MaterialPageRoute<void>(builder: (_) => RiffTreeScreen(artist: s.artist)));
      }),
      _HubItem(Icons.tune_rounded, 'Afinador de distorsión', 'Perillas para mover Tu mix',
          () => const AmpTunerScreen()),
      _HubItem(Icons.album_rounded, 'Bitácora de discos', 'Tu estantería de discos completos',
          () => const RecordLogScreen()),
    ]);
  }
}

class _HubItem {
  final IconData icon;
  final String title, subtitle;
  final Widget Function()? page;
  final Future<void> Function(BuildContext)? action;
  const _HubItem(this.icon, this.title, this.subtitle, this.page, {this.action});
}

class _Hub extends StatelessWidget {
  final String title, intro;
  final List<_HubItem> items;
  const _Hub({required this.title, required this.intro, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(intro, style: TextStyle(color: context.palette.textDim, height: 1.4)),
          const SizedBox(height: 12),
          for (final it in items)
            Card(
              child: ListTile(
                minVerticalPadding: 12,
                leading: Icon(it.icon, color: context.palette.amber),
                title: Text(it.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(it.subtitle, style: TextStyle(color: context.palette.textDim)),
                trailing: (it.page != null || it.action != null)
                    ? const Icon(Icons.chevron_right_rounded)
                    : null,
                onTap: it.page != null
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => it.page!()))
                    : it.action == null
                        ? null
                        : () => it.action!(context),
              ),
            ),
        ],
      ),
    );
  }
}

/// Fila de Inicio con las dos secciones.
class HomeHubsRow extends StatelessWidget {
  const HomeHubsRow({super.key});

  Widget _card(BuildContext context, IconData i, String t, String s, Widget page) =>
      Expanded(
        child: Material(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => page)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(i, color: context.palette.amber),
                const SizedBox(height: 8),
                Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(s,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      // Las dos tarjetas con el mismo alto, aunque una tenga más texto.
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _card(context, Icons.local_fire_department_rounded, 'En vivo',
              'Conciertos y quiniela', const LiveHubScreen()),
          const SizedBox(width: 10),
          _card(context, Icons.school_rounded, 'Aprender',
              'Historia y discos', const LearnHubScreen()),
        ]),
      ),
    );
  }
}
