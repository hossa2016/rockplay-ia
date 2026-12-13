import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:io';

import '../services/auto_continue.dart';
import '../services/backup_service.dart';
import '../widgets/app_button.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'eq_screen.dart';

import '../services/ai_settings.dart';
import '../services/block_service.dart';
import '../services/data_saver.dart';
import '../theme/app_theme.dart';
import 'ai_settings_screen.dart';
import 'data_settings_screen.dart';
import '../widgets/undo.dart';
import '../widgets/sleep_wake_sheet.dart';
import 'onboarding_screen.dart';
import '../services/help_settings.dart';
import '../services/app_style.dart';
import '../services/intro_day.dart';
import 'seed_bands_screen.dart';
import 'log_screen.dart';
import 'hubs_screen.dart';
import '../services/music_mode.dart';
import 'mode_pick_screen.dart';
import '../widgets/section_header.dart';
import '../services/dj_voice.dart';
import '../features/taste/taste_screen.dart';
import '../widgets/dispose_with.dart';
import '../features/settings/settings_viewmodel.dart';

part 'settings/settings_backup.dart';
part 'settings/settings_pickers.dart';

/// Un solo lugar para todos los ajustes (agrupados). Lo que se muestra y
/// cada cambio pasan por [SettingsViewModel].
class SettingsHubScreen extends ConsumerStatefulWidget {
  const SettingsHubScreen({super.key});

  @override
  ConsumerState<SettingsHubScreen> createState() => _SettingsHubScreenState();
}

class _SettingsHubScreenState extends ConsumerState<SettingsHubScreen> {
  SettingsViewModel get _vm => ref.read(settingsViewModelProvider.notifier);

  /// Vuelve a leer caché, copia y claves (al volver de otra pantalla).
  Future<void> _load() => _vm.refresh();

  void _versionTap() {
    final on = _vm.versionTap();
    if (on == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(on
            ? 'Modo para desarrolladores activado: el registro de errores está en Datos.'
            : 'Modo para desarrolladores apagado.')));
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(settingsViewModelProvider);
    return Scaffold(
      appBar: AppBar(title: AppTitle('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          _group('GENERAL'),
          _box([
            _row(
                st.general
                    ? Icons.graphic_eq_rounded
                    : Icons.bolt_rounded,
                'Modo de música',
                st.general
                    ? 'Todos los géneros · Pulso'
                    : 'Solo rock · RockPlay',
                () => _go(const MusicModeScreen()),
                tip: 'Decide si la app es solo de rock o de todos los géneros. Cambia colores, textos, mixes, asistente y conciertos.'),
            _row(Icons.palette_outlined, 'Estilo',
                st.styleLabel,
                _pickStyle,
                tip: 'Cambia el aspecto de toda la app: Cristal, Clásico, Amplificador o Minimal. Tu música y tus listas no cambian.'),
            _row(Icons.vpn_key_rounded, 'Inteligencia artificial', st.aiLabel,
                () => _go(const AiSettingsScreen()),
                badge: st.aiOn ? null : '!',
                tip: 'Pega aquí tus claves gratis de Gemini o Groq para que el asistente piense con IA.'),
          ]),
          _group('SONIDO'),
          _box([
            _row(Icons.equalizer_rounded, 'Ecualizador',
                st.eqLabel,
                () => _go(const EqScreen()),
                tip: 'Ajusta graves y agudos con preajustes; el asistente sugiere el mejor para cada canción.'),
            _switchRow(
                Icons.volume_up_rounded,
                'Volumen parejo',
                'Iguala canciones fuertes y bajitas',
                st.loudness,
                _vm.setLoudness),
            _row(
                Icons.swap_calls_rounded,
                'Paso entre canciones',
                st.fadeLabel,
                _pickFade,
                tip: 'Baja el volumen al final de una canción y lo sube al empezar la siguiente.'),
            _switchRow(
                Icons.record_voice_over_rounded,
                'Locutor IA',
                'Te cuenta qué suena entre canciones',
                st.djOn,
                _vm.setDj),
            _row(
                Icons.radio_rounded,
                'Tu emisora',
                st.stationLabel,
                _pickStation,
                tip: 'Ponle nombre a tu emisora y elige qué tan seguido habla el locutor.'),
          ]),
          _group('TU GUSTO'),
          _box([
            _row(Icons.favorite_border_rounded, st.myArtistsLabel,
                'Las que eliges para Tu mix',
                () => SeedBandsScreen.open(context),
                tip: 'Bandas que cuentan como favoritas desde el primer día.'),
            _row(Icons.psychology_alt_outlined, 'Mi gusto musical',
                'Lo que te gusta y lo que no, para el asistente',
                () => _go(const TasteScreen()),
                tip: 'Escribe con tus palabras qué te gusta y qué no quieres oír. El asistente lo tiene en cuenta siempre.'),
            _row(Icons.science_outlined, 'Laboratorio',
                'Pogo, árbol del riff, afinador de distorsión y bitácora de discos',
                () => _go(const LabHubScreen()),
                tip: 'Funciones experimentales que salieron de las pantallas principales.'),
            _row(Icons.filter_alt_outlined, 'Filtros',
                st.blockedLabel,
                _showFilters,
                tip: 'Artistas que bloqueaste. Si YouTube no deja sonar una versión en apps, la app busca otra sola; no tienes que hacer nada.'),
          ]),
          _group('REPRODUCCIÓN'),
          _box([
            _switchRow(
                Icons.all_inclusive_rounded,
                'Seguir con música parecida',
                'Al acabar la cola, la música no se detiene',
                st.autoContinue,
                _vm.setAutoContinue),
            _switchRow(
                Icons.download_for_offline_outlined,
                'Guardar lo que escucho',
                'Lo que suena completo queda sin internet',
                st.autoSave, (v) async {
              final m = ScaffoldMessenger.of(context);
              final err = await _vm.setAutoSave(v);
              if (err != null) {
                m.showSnackBar(SnackBar(persist: false, content: Text(err)));
              }
            }),
            _switchRow(
                Icons.phonelink_lock_rounded,
                'Modo bolsillo',
                'Pantalla apagada: descargas o radio en vez de YouTube',
                st.pocketMode,
                _vm.setPocketMode),
          ]),
          _group('BATERÍA Y AVISOS'),
          _box([
            _switchRow(
                Icons.battery_saver_rounded,
                'Ahorro de batería',
                st.systemSaver
                    ? 'Activo por el ahorro del teléfono'
                    : 'Sin animaciones ni desenfoque',
                st.batterySaver, (v) async {
              final m = ScaffoldMessenger.of(context);
              final msg = await _vm.setBatterySaver(v);
              if (msg != null) m.showSnackBar(SnackBar(content: Text(msg)));
            }),
            _switchRow(
                Icons.nightlife_rounded,
                'Modo noche de concierto',
                st.concertNight != null
                    ? 'Hoy toca ${st.concertNight}: ahorro desde las 5 p. m.'
                    : 'Ahorro desde las 5 p. m. el día de tu concierto',
                st.concertNightOn,
                _vm.setConcertNightOn),
            _switchRow(
                Icons.notifications_active_outlined,
                'Avisos de conciertos',
                'La víspera y el día después (quiniela y flyers)',
                st.habitReminders,
                _vm.setHabitReminders),
            _switchRow(
                Icons.directions_car_outlined,
                'Mis listas en el carro',
                st.autoBrowse
                    ? 'Android Auto muestra favoritos, historial y emisoras'
                    : 'Apagado: ninguna otra app puede leer tus listas',
                st.autoBrowse,
                _vm.setAutoBrowse),
            _row(Icons.alarm_rounded, 'Despertador',
                'Despierta con Tu mix, una lista o la radio',
                () => showSleepWakeSheet(context, showTimer: false),
                tip: 'Alarmas que suenan con tu música a la hora que elijas.'),
          ]),
          _group('DATOS'),
          _box([
            _row(Icons.backup_rounded, 'Copia de seguridad',
                st.backupLabel(DateTime.now()), _showBackup,
                badge: st.backupDue ? '!' : null,
                tip: 'Guarda tus favoritas, listas, historial y ajustes en un archivo para no perderlos si reinstalas.'),
            _row(Icons.storage_rounded, 'Almacenamiento',
                '${_size(st.cacheBytes)} en uso',
                () => _go(const DataSettingsScreen()),
                tip: 'Guarda portadas y datos para no bajarlos otra vez. Aquí puedes borrarlo.'),
            _row(Icons.info_outline_rounded, 'De dónde sale la música',
                'YouTube, radio y tus archivos', _showSources),
            if (st.devMode)
              _row(Icons.bug_report_outlined, 'Registro de errores',
                  'Modo para desarrolladores: lo que falló, para revisarlo o enviarlo',
                  () => _go(const LogScreen())),
          ]),
          // Perillas técnicas, plegadas.
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Container(
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
                border: Border.all(color: context.palette.outline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  leading: _iconBox(Icons.settings_suggest_rounded),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  title: const Text('Avanzado',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('Tamaños de listas y mixes',
                      style: TextStyle(
                          color: context.palette.textDim, fontSize: AppType.label)),
                  children: [
                    Divider(height: 1, color: context.palette.outline),
                    _row(Icons.format_list_numbered_rounded, 'Listas del asistente',
                        '${st.maxSongs} canciones como máximo', _pickListSize,
                        tip: 'Cuántas canciones como máximo trae el asistente. Menos es más rápido.'),
                    Divider(height: 1, color: context.palette.outline),
                    _row(Icons.tune_rounded, 'Mixes',
                        'Hasta ${st.mixSongs} canciones y ${st.mixArtists} artistas',
                        _pickMixSize,
                        tip: 'Cuántas canciones y artistas usan Tu mix, los géneros y el Mix de artista.'),
                  ],
                ),
              ),
            ),
          ),
          _group('AYUDA'),
          _box([
            _row(Icons.slideshow_rounded, 'Ver la guía de bienvenida',
                'Repasa para qué sirve cada parte', () async {
              await _vm.resetTips();
              if (!context.mounted) return;
              await Navigator.of(context).push(MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => const OnboardingScreen()));
            }),
            _switchRow(Icons.lightbulb_outline_rounded, 'Mostrar explicaciones',
                'Textos de ayuda bajo cada opción y consejos',
                st.showTips, _vm.setShowTips),
          ]),
          const SizedBox(height: 18),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) {
              final p = snap.data;
              // 7 toques seguidos activan o apagan el modo para desarrolladores.
              return Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _versionTap,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      p == null ? st.appName : '${st.appName} ${p.version} · compilación ${p.buildNumber}',
                      style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

Future<void> showSkippedDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final counts = <String, int>{};
        for (final v in BadVideos.names.values.toList().reversed) {
          counts[v] = (counts[v] ?? 0) + 1;
        }
        final saved = [
          for (final e in counts.entries)
            e.value > 1 ? '${e.key}  (${e.value} versiones)' : e.key
        ];
        final unnamed = BadVideos.ids.length - BadVideos.names.length;
        return AlertDialog(
          title: const Text('Versiones reemplazadas'),
          content: SizedBox(
            width: double.maxFinite,
            child: BadVideos.ids.isEmpty && SkipLog.entries.isEmpty
                ? const Text('Todavía no se ha saltado ninguna.')
                : ListView(shrinkWrap: true, children: [
                    Text(
                        '${BadVideos.ids.length} versiones de YouTube no se pueden reproducir en apps. La app ya las cambia por otra versión de la misma canción; no tienes que hacer nada.',
                        style: TextStyle(
                            color: context.palette.textDim, fontSize: AppType.caption)),
                    const SizedBox(height: 10),
                    for (final e in saved)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(e, style: const TextStyle(fontSize: AppType.bodySm)),
                      ),
                    if (unnamed > 0)
                      Text('Y $unnamed más guardadas antes, sin nombre.',
                          style: TextStyle(
                              color: context.palette.textDim, fontSize: AppType.caption)),
                    if (SkipLog.entries.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('De esta sesión (motivo técnico)',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      for (final e in SkipLog.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(e,
                              style: const TextStyle(fontSize: AppType.caption)),
                        ),
                    ],
                  ]),
          ),
          actions: [
            if (BadVideos.ids.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final ok = await confirmAction(c,
                      title: '¿Olvidar todas?',
                      message:
                          'Volverán a salir en tus búsquedas y la app intentará reproducirlas otra vez.',
                      confirmLabel: 'Olvidar');
                  if (!ok) return;
                  await BadVideos.clear();
                  set(() {});
                },
                child: const Text('Olvidar todas'),
              ),
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cerrar')),
          ],
        );
      }),
  );
}



/// Vista previa de un estilo: una tarjeta *Tu mix* y un botón de play
/// dibujados con sus colores (M10).
class _StylePreview extends StatelessWidget {
  final AppStyle style;
  final bool selected;
  final VoidCallback onTap;
  const _StylePreview(
      {required this.style, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = MusicModeService.general;
    late Color bg, playBg, playIcon, line;
    late List<Color> card;
    late double r;
    var glow = false;
    switch (style) {
      case AppStyle.clasico:
        bg = g ? const Color(0xFF0B0A14) : const Color(0xFF0A0A0D);
        card = g
            ? const [Color(0xFF5B3FE0), Color(0xFF15103A)]
            : const [Color(0xFFB3201B), Color(0xFF1A1014)];
        playBg = g ? const Color(0xFF6A4CF0) : const Color(0xFFE5332E);
        playIcon = Colors.white;
        line = const Color(0x33FFB02E);
        r = 12;
        glow = true;
      case AppStyle.amplificador:
        bg = const Color(0xFF15120F);
        card = g
            ? const [Color(0xFF5B3FE0), Color(0xFF15103A)]
            : const [Color(0xFFB8561A), Color(0xFF2E1406)];
        playBg = g ? const Color(0xFF5B3FE0) : const Color(0xFFB8561A);
        playIcon = Colors.white;
        line = const Color(0xFF3A3226);
        r = 5;
      case AppStyle.cristal:
        // Vidrio claro sobre el color del modo.
        bg = g ? const Color(0xFF2A1F6B) : const Color(0xFF5A0F0D);
        card = const [Color(0x40FFFFFF), Color(0x14FFFFFF)];
        playBg = g ? const Color(0xFF6A4CF0) : const Color(0xFFE5332E);
        playIcon = Colors.white;
        line = const Color(0x55FFFFFF);
        r = 14;
        glow = true;
      case AppStyle.minimal:
        bg = const Color(0xFF0B0B0C);
        card = const [Color(0xFF1C1C1F), Color(0xFF1C1C1F)];
        playBg = const Color(0xFFF4F4F6);
        playIcon = const Color(0xFF0B0B0C);
        line = const Color(0xFF26262A);
        r = 6;
    }
    return Semantics(
      button: true,
      selected: selected,
      label: 'Estilo ${AppStyleService.label(style)}',
      child: InkWell(
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
        onTap: onTap,
        child: ExcludeSemantics(
          child: Column(children: [
            AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.fast),
              height: 150,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: bg,
                gradient: style == AppStyle.cristal
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          playBg,
                          bg,
                          g ? const Color(0xFF2EC5D3) : const Color(0xFFFFB02E),
                        ],
                      )
                    : null,
                borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
                border: Border.all(
                    color: selected ? context.palette.red : context.palette.outline,
                    width: selected ? 2 : 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 70,
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(r),
                      gradient: LinearGradient(colors: card),
                      border: Border.all(color: line),
                    ),
                    child: Text(
                        style == AppStyle.minimal ? 'Tu mix' : 'TU MIX',
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: style == AppStyle.minimal
                                ? const Color(0xFFF4F4F6)
                                : const Color(0xFFFFD27A))),
                  ),
                  const Spacer(),
                  Row(children: [
                    Expanded(
                      child: Container(
                          height: 3,
                          color: style == AppStyle.minimal
                              ? const Color(0xFF26262A)
                              : playBg.withValues(alpha: 0.6)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: playBg,
                        boxShadow: glow
                            ? [
                                BoxShadow(
                                    color: playBg.withValues(alpha: 0.5),
                                    blurRadius: 10)
                              ]
                            : null,
                      ),
                      child: Icon(Icons.play_arrow_rounded,
                          size: 22, color: playIcon),
                    ),
                  ]),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(AppStyleService.label(style),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: AppType.label,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? AppColors.text : context.palette.textDim)),
          ]),
        ),
      ),
    );
  }
}
