import 'dart:async';
import '../services/auto_save.dart';
import 'package:flutter/material.dart';
import 'dart:io';

import '../services/auto_continue.dart';
import '../services/loudness_service.dart';
import '../services/backup_service.dart';
import '../widgets/app_button.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/eq_service.dart';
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
import 'amp_tuner_screen.dart';
import '../services/music_mode.dart';
import 'mode_pick_screen.dart';
import '../widgets/section_header.dart';
import '../services/dj_voice.dart';
import '../services/habit_reminders.dart';
import '../services/pocket_mode.dart';
import 'taste_screen.dart';

/// Un solo lugar para todos los ajustes (agrupados).
class SettingsHubScreen extends StatefulWidget {
  const SettingsHubScreen({super.key});

  @override
  State<SettingsHubScreen> createState() => _SettingsHubScreenState();
}

class _SettingsHubScreenState extends State<SettingsHubScreen> {
  int _bytes = 0;

  @override
  void initState() {
    super.initState();
    HelpSettings.showTips.addListener(_refresh);
    _load();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    HelpSettings.showTips.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _load() async {
    await AiSettings.instance.load();
    await DataSaver.instance.load();
    await BlockService.instance.ensureLoaded();
    await BadVideos.load();
    final b = await DataSaver.instance.sizeBytes();
    final lb = await BackupService.lastBackup();
    final due = await BackupService.due();
    if (mounted) {
      setState(() {
        _lastBackup = lb;
        _backupDue = due;
        _bytes = b;
      });
    }
  }

  DateTime? _lastBackup;
  bool _backupDue = false;

  String _backupLabel() {
    final l = _lastBackup;
    if (l == null) return 'Nunca la has hecho';
    final d = DateTime.now().difference(l).inDays;
    return d == 0 ? 'Última: hoy' : 'Última: hace $d ${d == 1 ? 'día' : 'días'}';
  }

  Future<void> _showBackup() async {
    var keys = false;
    final pass = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Copia de seguridad',
                    style: TextStyle(fontSize: AppType.title, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                    'Crea un archivo con tus favoritas, listas, historial, escuchas, emisoras, alarmas y ajustes de los dos modos. Guárdalo en Drive o envíatelo por WhatsApp.',
                    style: TextStyle(color: AppColors.textDim, height: 1.4)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Incluir las claves de IA'),
                  subtitle: Text('Van cifradas con una contraseña que eliges ahora.',
                      style: TextStyle(color: AppColors.textDim, fontSize: AppType.caption)),
                  value: keys,
                  onChanged: (v) => set(() => keys = v),
                ),
                if (keys)
                  TextField(
                    controller: pass,
                    obscureText: true,
                    onChanged: (_) => set(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Contraseña para las claves',
                      helperText: 'Mínimo 8 caracteres. Sin ella no se pueden recuperar.',
                    ),
                  ),
                const SizedBox(height: 8),
                AppButton.primary(
                  label: 'Exportar copia',
                  icon: Icons.upload_file_rounded,
                  onPressed: keys && pass.text.length < 8 ? null : () async {
                    final pw = pass.text;
                    Navigator.of(ctx).pop();
                    try {
                      await BackupService.export(keys: keys, password: pw);
                    } catch (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text('No se pudo crear la copia.')));
                      }
                    }
                    unawaited(_load());
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _importBackup();
                  },
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Restaurar desde un archivo'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _importBackup() async {
    Map<String, dynamic>? j;
    try {
      j = await BackupService.pick();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Ese archivo no es una copia de RockPlay IA.')));
      }
      return;
    }
    if (j == null || !mounted) return;
    final merge = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Cómo restaurar?'),
        content: const Text(
            '«Combinar» suma la copia a lo que ya tienes, sin repetir canciones.\n'
            '«Reemplazar» cambia tus datos por los de la copia.\n\n'
            'Al terminar, la app se cierra; ábrela de nuevo para ver tus datos.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Reemplazar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Combinar')),
        ],
      ),
    );
    if (merge == null || !mounted) return;
    // Claves cifradas: se pide la contraseña antes de tocar nada.
    Map<String, dynamic>? sealed;
    if (BackupService.hasSealedKeys(j)) {
      sealed = await _askBackupPassword(j);
      if (!mounted) return;
    }
    // Aviso antes de restaurar: después se cierra al instante, sin que nada
    // alcance a escribir datos viejos encima.
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => const AlertDialog(
        content: Row(children: [
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 16),
          Expanded(child: Text('Restaurando… la app se cerrará al terminar.')),
        ]),
      ),
    ));
    try {
      await BackupService.restore(j, merge: merge, keys: sealed);
    } catch (_) {
      // Copia dañada: se cierra el aviso y se explica; la app no se cierra.
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo restaurar: el archivo está dañado o incompleto.')));
      }
      return;
    }
    exit(0);
  }


  /// Aviso honesto sobre la fuente de audio (recomendación de la auditoría).
  Future<void> _showSources() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('De dónde sale la música'),
          content: const SingleChildScrollView(
            child: Text(
              'Casi todas las canciones suenan con el reproductor oficial de '
              'YouTube dentro de la app. Eso tiene límites:\n\n'
              '• En algunos teléfonos se detiene con la pantalla apagada.\n'
              '• Gasta más datos y batería que un archivo de audio.\n'
              '• Depende de YouTube: si cambia sus reglas, puede dejar de sonar.\n\n'
              'Batería con la pantalla apagada (aproximado, sin medir en tu teléfono):\n'
              '• YouTube dentro de la app: alto (el teléfono decodifica un video que no ves).\n'
              '• Radio: medio (solo audio por internet).\n'
              '• Descargas y tus MP3: bajo (sin internet ni video).\n'
              'El «Modo bolsillo» cambia solo a tus descargas o a la radio al apagar la pantalla.\n\n'
              'Para escuchar con la pantalla apagada y sin datos, usa la radio, '
              'importa tus MP3 o descarga canciones en «Sin internet». Las '
              'descargas y «Guardar lo que escucho» son opciones avanzadas y '
              'van por tu cuenta: los términos de YouTube no permiten descargar.',
              style: TextStyle(height: 1.45),
            ),
          ),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(c), child: const Text('Entendido')),
          ],
        ),
      );

  /// Pide la contraseña de las claves. Null: se restaura sin claves.
  Future<Map<String, dynamic>?> _askBackupPassword(Map<String, dynamic> j) async {
    String? error;
    final c = TextEditingController();
    while (true) {
      if (!mounted) break;
      final pw = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Claves de IA cifradas'),
          content: TextField(
            controller: c,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(
                labelText: 'Contraseña de la copia', errorText: error),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Seguir sin claves')),
            FilledButton(
                onPressed: () => Navigator.pop(d, c.text),
                child: const Text('Abrir')),
          ],
        ),
      );
      if (pw == null) return null;
      final keys = await BackupService.openKeys(j, pw);
      if (keys != null) return keys;
      error = 'Contraseña incorrecta';
    }
    return null;
  }

  Future<void> _go(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    unawaited(_load());
  }

  String _size(int b) {
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  Future<void> _pickStyle() async {
    final cur = AppStyleService.style.value;
    final picked = await showModalBottomSheet<AppStyle>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
         child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: Text('Estilo', style: AppType.oswald(AppType.title)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Text(
                    'Así se ve cada uno. La música sigue sonando al cambiarlo.',
                    style: TextStyle(
                        fontSize: AppType.label, color: AppColors.textDim)),
              ),
              // 2 × 2: vistas previas más grandes y legibles que 4 en fila.
              for (final pair in const [
                [AppStyle.clasico, AppStyle.amplificador],
                [AppStyle.minimal, AppStyle.cristal],
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final st in pair)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: _StylePreview(
                              style: st,
                              selected: st == cur,
                              onTap: () => Navigator.pop(ctx, st),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(AppStyleService.describe(cur),
                    style: TextStyle(
                        fontSize: AppType.label, color: AppColors.textDim)),
              ),
              StatefulBuilder(
                builder: (ctx, set) => Column(children: [
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text('Animación de inicio'),
                    subtitle: Text('La primera vez que abres la app cada día.',
                        style: TextStyle(
                            color: AppColors.textDim, fontSize: AppType.caption)),
                    value: IntroDay.enabled,
                    onChanged: (v) async {
                      await IntroDay.setEnabled(v);
                      set(() {});
                    },
                  ),
                  if (cur == AppStyle.cristal)
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: const Text('Reducir transparencia'),
                      subtitle: Text(
                          AppStyleService.lowEnd
                              ? 'Este teléfono ya usa el vidrio liviano para cuidar la batería.'
                              : 'Vidrio sin desenfoque y fondo quieto: más contraste y menos batería.',
                          style: TextStyle(
                              color: AppColors.textDim, fontSize: AppType.caption)),
                      value: AppStyleService.reduceGlass.value,
                      onChanged: (v) async {
                        await AppStyleService.setReduceGlass(v);
                        set(() {});
                      },
                    ),
                ]),
              ),
            ],
          ),
         ),
        ),
      ),
    );
    if (picked == null || picked == cur) return;
    await AppStyleService.set(picked);
  }

  /// Caja de ícono común (la misma de cada fila de Ajustes).
  Widget _iconBox(IconData icon) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
        ),
        child: Icon(icon, size: 22),
      );

  /// Fila con interruptor, alineada con las demás filas.
  Widget _switchRow(IconData icon, String title, String subtitle, bool value,
      ValueChanged<bool> onChanged) {
    return Semantics(
      toggled: value,
      label: title,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              _iconBox(icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: AppType.body, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: AppType.label, color: AppColors.textDim)),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _group(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(t,
            style: TextStyle(
                fontSize: AppType.caption,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
                color: AppColors.amber)),
      );

  Widget _box(List<Widget> rows) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
          border: Border.all(color: AppColors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: AppColors.outline),
            rows[i],
          ],
        ]),
      );

  Widget _row(IconData icon, String title, String value, VoidCallback onTap,
      {String? badge, String? tip}) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
              ),
              child: Icon(icon, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: AppType.body, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(value,
                      style: TextStyle(
                          fontSize: AppType.label, color: AppColors.textDim)),
                  if (tip != null && HelpSettings.showTips.value) ...[
                    const SizedBox(height: 4),
                    Text(tip,
                        style: TextStyle(
                            fontSize: AppType.caption,
                            height: 1.3,
                            color: AppColors.textFaint)),
                  ],
                ],
              ),
            ),
            if (badge != null)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(badge,
                    style: TextStyle(
                        color: AppColors.amber,
                        fontWeight: FontWeight.w800)),
              ),
            Icon(Icons.chevron_right_rounded,
                color: AppColors.textDim),
          ]),
        ),
      ),
    );
  }

  Widget _chips(List<int> opts, int cur, void Function(int) on) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final n in opts)
            ChoiceChip(
              label: Text('$n'),
              selected: cur == n,
              onSelected: (_) => on(n),
            ),
        ],
      );

  void _pickListSize() {
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final ai = AiSettings.instance;
        return AlertDialog(
          title: const Text('Canciones por lista'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Máximo de canciones que trae el asistente. Menos canciones = respuesta más rápida y menos gasto de tu cuota gratis.',
                  style: TextStyle(color: AppColors.textDim, fontSize: AppType.caption)),
              const SizedBox(height: 12),
              _chips(AiSettings.maxOptions, ai.maxSongs, (n) {
                set(() => ai.maxSongs = n);
                ai.save();
              }),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Listo')),
          ],
        );
      }),
    ).then((_) => _load());
  }

  void _pickMixSize() {
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final ds = DataSaver.instance;
        return AlertDialog(
          title: const Text('Tamaño de los mixes'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Aplica a Tu mix, los mixes por género y el Mix de artista. Menos = carga más rápida y menos datos.',
                    style:
                        TextStyle(color: AppColors.textDim, fontSize: AppType.caption)),
                const SizedBox(height: 12),
                const Text('Canciones (máximo)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                _chips(DataSaver.mixSongOptions, ds.mixSongs, (n) {
                  set(() => ds.mixSongs = n);
                  ds.save();
                }),
                const SizedBox(height: 12),
                const Text('Artistas (máximo)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                _chips(DataSaver.mixArtistOptions, ds.mixArtists, (n) {
                  set(() => ds.mixArtists = n);
                  ds.save();
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Listo')),
          ],
        );
      }),
    ).then((_) => _load());
  }

  void _showSkipped() => showSkippedDialog(context).then((_) => _load());

  /// «Filtros»: artistas bloqueados y canciones que no sonaron, juntos.
  void _showFilters() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Filtros',
                  style: TextStyle(
                      fontSize: AppType.titleSm, fontWeight: FontWeight.w800)),
            ),
          ),
          ListTile(
            minVerticalPadding: 12,
            leading: const Icon(Icons.block_rounded),
            title: const Text('Bloqueados y en descanso'),
            subtitle: Text(
                '${BlockService.instance.names.length} artistas, ${BlockService.instance.songs.length} canciones y ${BlockService.instance.rested.length} en descanso',
                style: TextStyle(color: AppColors.textDim)),
            onTap: () {
              Navigator.pop(c);
              _showBlocked();
            },
          ),
          ListTile(
            minVerticalPadding: 12,
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Versiones reemplazadas'),
            subtitle: Text(
                '${BadVideos.ids.length} que YouTube no deja reproducir',
                style: TextStyle(color: AppColors.textDim)),
            onTap: () {
              Navigator.pop(c);
              _showSkipped();
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _pickStation() async {
    final dj = DjVoice.instance;
    final ctrl = TextEditingController(text: dj.station.value);
    var every = dj.every.value;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Tu emisora'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctrl,
              maxLength: 30,
              decoration: const InputDecoration(
                  labelText: 'Nombre', hintText: 'Ej.: Radio Garaje'),
            ),
            const SizedBox(height: 8),
            const Align(
                alignment: Alignment.centerLeft,
                child: Text('El locutor habla cada…')),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final n in DjVoice.everyOptions)
                ChoiceChip(
                  label: Text('$n canciones'),
                  selected: every == n,
                  onSelected: (_) => set(() => every = n),
                ),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await dj.setStation(ctrl.text);
      await dj.setEvery(every);
    }
    ctrl.dispose();
  }

  Future<void> _pickFade() async {
    final v = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Paso entre canciones'),
        children: [
          for (var i = 0; i < FadePrefs.labels.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, i),
              child: Row(children: [
                Icon(
                    FadePrefs.mode.value == i
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: FadePrefs.mode.value == i
                        ? AppColors.amber
                        : AppColors.textDim),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(const [
                    'Sin transición (corte directo)',
                    'Suave (2 segundos)',
                    'Larga (6 segundos)'
                  ][i]),
                ),
              ]),
            ),
        ],
      ),
    );
    if (v != null) await FadePrefs.set(v);
  }

  void _showBlocked() {
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final names = BlockService.instance.names;
        final songs = BlockService.instance.songs;
        final rest = BlockService.instance.rested;
        return AlertDialog(
          title: const Text('Bloqueados y en descanso'),
          content: SizedBox(
            width: double.maxFinite,
            child: names.isEmpty && songs.isEmpty && rest.isEmpty
                ? const Text('No has bloqueado ni puesto a descansar ninguna canción.')
                : ListView(shrinkWrap: true, children: [
                    // «No me gusta › Descansar 30 días»: vuelven solas.
                    if (rest.isNotEmpty) ...[
                      Text('EN DESCANSO',
                          style: TextStyle(
                              fontSize: AppType.caption,
                              fontWeight: FontWeight.w800,
                              color: AppColors.amber)),
                      for (final r in rest)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(r.$2),
                          subtitle: Text(
                              'Vuelve el ${r.$3.day}/${r.$3.month}',
                              style: TextStyle(color: AppColors.textDim)),
                          trailing: TextButton(
                            onPressed: () async {
                              await BlockService.instance.unrestKey(r.$1);
                              set(() {});
                            },
                            child: const Text('Quitar'),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    if (names.isNotEmpty)
                      Text('ARTISTAS',
                          style: TextStyle(
                              fontSize: AppType.caption,
                              fontWeight: FontWeight.w800,
                              color: AppColors.amber)),
                    for (final n in names)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(n),
                        trailing: TextButton(
                          onPressed: () async {
                            await BlockService.instance.remove(n);
                            set(() {});
                          },
                          child: const Text('Desbloquear'),
                        ),
                      ),
                    if (songs.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('CANCIONES',
                          style: TextStyle(
                              fontSize: AppType.caption,
                              fontWeight: FontWeight.w800,
                              color: AppColors.amber)),
                      for (final n in songs)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(n),
                          trailing: TextButton(
                            onPressed: () async {
                              await BlockService.instance.removeSong(n);
                              set(() {});
                            },
                            child: const Text('Desbloquear'),
                          ),
                        ),
                    ],
                  ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cerrar')),
          ],
        );
      }),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final ai = AiSettings.instance;
    final ds = DataSaver.instance;
    final aiOn = ai.groqKey.trim().isNotEmpty || ai.geminiKey.trim().isNotEmpty;
    final aiLabel = ai.geminiKey.trim().isNotEmpty
        ? 'Gemini activa'
        : ai.groqKey.trim().isNotEmpty
            ? 'Groq activa'
            : 'Sin claves · usa reglas simples';
    final blocked = BlockService.instance.names.length;
    return Scaffold(
      appBar: AppBar(title: AppTitle('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          _group('GENERAL'),
          _box([
            _row(
                MusicModeService.general
                    ? Icons.graphic_eq_rounded
                    : Icons.bolt_rounded,
                'Modo de música',
                MusicModeService.general
                    ? 'Todos los géneros · Pulso'
                    : 'Solo rock · RockPlay',
                () => _go(const MusicModeScreen()),
                tip: 'Decide si la app es solo de rock o de todos los géneros. Cambia colores, textos, mixes, asistente y conciertos.'),
            _row(Icons.palette_outlined, 'Estilo',
                AppStyleService.label(AppStyleService.style.value),
                _pickStyle,
                tip: 'Cambia el aspecto de toda la app: Cristal, Clásico, Amplificador o Minimal. Tu música y tus listas no cambian.'),
            _row(Icons.vpn_key_rounded, 'Inteligencia artificial', aiLabel,
                () => _go(const AiSettingsScreen()),
                badge: aiOn ? null : '!',
                tip: 'Pega aquí tus claves gratis de Gemini o Groq para que el asistente piense con IA.'),
          ]),
          _group('SONIDO'),
          _box([
            _row(Icons.equalizer_rounded, 'Ecualizador',
                EqService.instance.enabled ? 'Activo · ${EqService.instance.preset}' : 'Apagado',
                () => _go(const EqScreen()),
                tip: 'Ajusta graves y agudos con preajustes; el asistente sugiere el mejor para cada canción.'),
            ValueListenableBuilder<bool>(
              valueListenable: LoudnessService.on,
              builder: (context, on, _) => _switchRow(
                  Icons.volume_up_rounded,
                  'Volumen parejo',
                  'Iguala canciones fuertes y bajitas',
                  on,
                  (v) => LoudnessService.instance.set(v)),
            ),
            ValueListenableBuilder<int>(
              valueListenable: FadePrefs.mode,
              builder: (context, m, _) => _row(
                  Icons.swap_calls_rounded,
                  'Paso entre canciones',
                  FadePrefs.labels[m],
                  _pickFade,
                  tip: 'Baja el volumen al final de una canción y lo sube al empezar la siguiente.'),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: DjVoice.instance.on,
              builder: (context, on, _) => _switchRow(
                  Icons.record_voice_over_rounded,
                  'Locutor IA',
                  'Te cuenta qué suena entre canciones',
                  on,
                  (v) => DjVoice.instance.set(v)),
            ),
            ListenableBuilder(
              listenable: Listenable.merge(
                  [DjVoice.instance.every, DjVoice.instance.station, DjVoice.instance.on]),
              builder: (context, _) => _row(
                  Icons.radio_rounded,
                  'Tu emisora',
                  '${DjVoice.instance.station.value.isEmpty ? 'Sin nombre' : DjVoice.instance.station.value}'
                      '${DjVoice.instance.on.value ? ' · habla cada ${DjVoice.instance.every.value} canciones' : ' · el Locutor IA está apagado'}',
                  _pickStation,
                  tip: 'Ponle nombre a tu emisora y elige qué tan seguido habla el locutor.'),
            ),
          ]),
          _group('TU GUSTO'),
          _box([
            _row(Icons.favorite_border_rounded, MusicModeService.profile.myArtists,
                'Las que eliges para Tu mix',
                () => SeedBandsScreen.open(context),
                tip: 'Bandas que cuentan como favoritas desde el primer día.'),
            _row(Icons.psychology_alt_outlined, 'Mi gusto musical',
                'Lo que te gusta y lo que no, para el asistente',
                () => _go(const TasteScreen()),
                tip: 'Escribe con tus palabras qué te gusta y qué no quieres oír. El asistente lo tiene en cuenta siempre.'),
            _row(Icons.tune_rounded, 'Afinador de distorsión',
                'Perillas para mover Tu mix',
                () => _go(const AmpTunerScreen()),
                tip: 'Ganancia, época, descubrimiento e idioma, como en un amplificador.'),
            _row(Icons.filter_alt_outlined, 'Filtros',
                blocked == 0 ? 'Ningún artista bloqueado' : '$blocked ${blocked == 1 ? 'artista bloqueado' : 'artistas bloqueados'}',
                _showFilters,
                tip: 'Artistas que bloqueaste. Si YouTube no deja sonar una versión en apps, la app busca otra sola; no tienes que hacer nada.'),
          ]),
          _group('REPRODUCCIÓN'),
          _box([
            ValueListenableBuilder<bool>(
              valueListenable: AutoContinue.on,
              builder: (context, on, _) => _switchRow(
                  Icons.all_inclusive_rounded,
                  'Seguir con música parecida',
                  'Al acabar la cola, la música no se detiene',
                  on,
                  (v) => AutoContinue.set(v)),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: AutoSave.instance.on,
              builder: (context, on, _) => _switchRow(
                  Icons.download_for_offline_outlined,
                  'Guardar lo que escucho',
                  'Lo que suena completo queda sin internet',
                  on, (v) async {
                final m = ScaffoldMessenger.of(context);
                if (!v) {
                  await AutoSave.instance.disable();
                  return;
                }
                final err = await AutoSave.instance.enable();
                if (err != null) {
                  m.showSnackBar(SnackBar(persist: false, content: Text(err)));
                }
              }),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: PocketMode.instance.on,
              builder: (context, on, _) => _switchRow(
                  Icons.phonelink_lock_rounded,
                  'Modo bolsillo',
                  'Pantalla apagada: descargas o radio en vez de YouTube',
                  on,
                  (v) => PocketMode.instance.set(v)),
            ),
          ]),
          _group('BATERÍA Y AVISOS'),
          _box([
            ListenableBuilder(
              listenable: Listenable.merge(
                  [AppStyleService.saverManual, AppStyleService.systemSaver]),
              builder: (context, _) => _switchRow(
                  Icons.battery_saver_rounded,
                  'Ahorro de batería',
                  AppStyleService.systemSaver.value
                      ? 'Activo por el ahorro del teléfono'
                      : 'Sin animaciones ni desenfoque',
                  AppStyleService.batterySaver.value,
                  (v) {
                    if (AppStyleService.systemSaver.value) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Se apaga solo al quitar el ahorro de batería del teléfono.')));
                      return;
                    }
                    if (!v && AppStyleService.concertNight.value != null &&
                        AppStyleService.concertNightOn.value) {
                      AppStyleService.setConcertNightOn(false);
                    }
                    AppStyleService.setSaver(v);
                  }),
            ),
            ListenableBuilder(
              listenable: Listenable.merge(
                  [AppStyleService.concertNightOn, AppStyleService.concertNight]),
              builder: (context, _) => _switchRow(
                  Icons.nightlife_rounded,
                  'Modo noche de concierto',
                  AppStyleService.concertNight.value != null
                      ? 'Hoy toca ${AppStyleService.concertNight.value}: ahorro desde las 5 p. m.'
                      : 'Ahorro desde las 5 p. m. el día de tu concierto',
                  AppStyleService.concertNightOn.value,
                  (v) => AppStyleService.setConcertNightOn(v)),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: HabitReminders.on,
              builder: (context, on, _) => _switchRow(
                  Icons.notifications_active_outlined,
                  'Avisos de conciertos',
                  'La víspera y el día después (quiniela y flyers)',
                  on,
                  (v) => HabitReminders.setEnabled(v)),
            ),
            _row(Icons.alarm_rounded, 'Despertador',
                'Despierta con Tu mix, una lista o la radio',
                () => showSleepWakeSheet(context, showTimer: false),
                tip: 'Alarmas que suenan con tu música a la hora que elijas.'),
          ]),
          _group('DATOS'),
          _box([
            _row(Icons.backup_rounded, 'Copia de seguridad',
                _backupLabel(), _showBackup,
                badge: _backupDue ? '!' : null,
                tip: 'Guarda tus favoritas, listas, historial y ajustes en un archivo para no perderlos si reinstalas.'),
            _row(Icons.storage_rounded, 'Almacenamiento',
                '${_size(_bytes)} en uso',
                () => _go(const DataSettingsScreen()),
                tip: 'Guarda portadas y datos para no bajarlos otra vez. Aquí puedes borrarlo.'),
            _row(Icons.info_outline_rounded, 'De dónde sale la música',
                'YouTube, radio y tus archivos', _showSources),
            _row(Icons.bug_report_outlined, 'Registro de errores',
                'Lo que falló, para revisarlo o enviarlo',
                () => _go(const LogScreen())),
          ]),
          // Perillas técnicas, plegadas.
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
                border: Border.all(color: AppColors.outline),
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
                          color: AppColors.textDim, fontSize: AppType.label)),
                  children: [
                    Divider(height: 1, color: AppColors.outline),
                    _row(Icons.format_list_numbered_rounded, 'Listas del asistente',
                        '${ai.maxSongs} canciones como máximo', _pickListSize,
                        tip: 'Cuántas canciones como máximo trae el asistente. Menos es más rápido.'),
                    Divider(height: 1, color: AppColors.outline),
                    _row(Icons.tune_rounded, 'Mixes',
                        'Hasta ${ds.mixSongs} canciones y ${ds.mixArtists} artistas',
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
              await HelpSettings.resetTips();
              if (!context.mounted) return;
              await Navigator.of(context).push(MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => const OnboardingScreen()));
            }),
            _switchRow(Icons.lightbulb_outline_rounded, 'Mostrar explicaciones',
                'Textos de ayuda bajo cada opción y consejos',
                HelpSettings.showTips.value, HelpSettings.setShowTips),
          ]),
          const SizedBox(height: 18),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) {
              final p = snap.data;
              return Center(
                child: Text(
                  p == null ? MusicModeService.appName : '${MusicModeService.appName} ${p.version} · compilación ${p.buildNumber}',
                  style: TextStyle(fontSize: AppType.caption, color: AppColors.textFaint),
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
                            color: AppColors.textDim, fontSize: AppType.caption)),
                    const SizedBox(height: 10),
                    for (final e in saved)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(e, style: const TextStyle(fontSize: AppType.bodySm)),
                      ),
                    if (unnamed > 0)
                      Text('Y $unnamed más guardadas antes, sin nombre.',
                          style: TextStyle(
                              color: AppColors.textDim, fontSize: AppType.caption)),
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
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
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
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
                border: Border.all(
                    color: selected ? AppColors.red : AppColors.outline,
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
                    color: selected ? AppColors.text : AppColors.textDim)),
          ]),
        ),
      ),
    );
  }
}
