part of '../offline_screen.dart';

/// Acciones de la pantalla: importar, copiar, borrar, ordenar.
/// Separado de offline_screen.dart solo para ordenar: mismos métodos.
extension _OfflineActions on OfflineScreenState {
  Future<void> _import() async {
    if (_picking) return;
    _picking = true;
    List<PlatformFile> files;
    ImportTarget? target;
    try {
      final r = await FilePicker.platform
          .pickFiles(type: FileType.audio, allowMultiple: true);
      files = [
        for (final f in r?.files ?? const <PlatformFile>[])
          if (f.path != null) f
      ];
      final noPath = (r?.files.length ?? 0) - files.length;
      AppLog.i('mp3', 'Elegidos ${r?.files.length ?? 0} archivos'
          '${noPath > 0 ? ' ($noPath sin ruta)' : ''}');
      if (files.isEmpty) {
        if (noPath > 0) _say('Android no me dio acceso a esos archivos. Prueba elegirlos desde «Archivos» o «Descargas».');
        return;
      }
      // Si Android recargó esta pantalla mientras elegías, la hoja se abre
      // igual (antes no aparecía y no se cargaba nada).
      final ctx = mounted ? context : AppNavigator.context;
      if (ctx == null || !ctx.mounted) {
        AppLog.w('offline_screen', 'Sin pantalla para preguntar dónde guardar');
        return;
      }
      // Se pregunta antes de copiar: cancelar no carga nada.
      target = await pickImportTarget(ctx, files.length);
      AppLog.i('mp3', target == null
          ? 'Carga cancelada'
          : 'Guardar en ${target.list?.name ?? 'Mis MP3'}');
      if (target == null) return;
    } catch (e) {
      AppLog.w('offline_screen', e);
      _say('No pude abrir esos archivos.');
      return;
    } finally {
      _picking = false;
    }
    await _copy(files, target);
  }

  Future<void> _copy(List<PlatformFile> files, ImportTarget target) async {
    if (mounted) _rebuild(() => _importing = true);
    try {
      final songs = <Song>[];
      var failed = 0;
      for (final f in files) {
        // Un archivo dañado no frena a los demás.
        try {
          songs.add(await _dl.importFile(f.path!, f.name));
        } catch (e) {
          failed++;
          AppLog.w('offline_screen', e);
        }
      }
      final list = target.list;
      if (list != null && songs.isNotEmpty) {
        await PlaylistService.instance.addMany(list.id, songs);
        PlaybackUi.instance.bumpLibrary();
      }
      AppLog.i('mp3', 'Cargadas ${songs.length}, fallaron $failed');
      final n = songs.length;
      final what = n == 1
          ? 'Se agregó 1 canción'
          : 'Se agregaron ${thousands(n)} canciones';
      final bad = failed == 0
          ? ''
          : (failed == 1
              ? ' 1 archivo no se pudo abrir.'
              : ' ${thousands(failed)} archivos no se pudieron abrir.');
      _say(n == 0
          ? 'No pude abrir esos archivos.'
          : (list == null ? '$what.' : '$what a «${list.name}».') + bad);
    } catch (e) {
      AppLog.w('offline_screen', e);
      _say('No pude abrir esos archivos.');
    } finally {
      if (mounted) _rebuild(() => _importing = false);
    }
  }

  /// Los MP3 que ya tienes van a una lista (nueva o existente) sin volver a
  /// copiarlos.
  Future<void> _allToList() async {
    final songs = [for (final o in _dl.itemsOf(mp3: true)) o.song];
    if (songs.isEmpty) return;
    final target = await pickImportTarget(context, songs.length, existing: true);
    final list = target?.list;
    if (list == null) return;
    final n = await PlaylistService.instance.addMany(list.id, songs);
    PlaybackUi.instance.bumpLibrary();
    final rest = songs.length - n;
    _say(n == 0
        ? 'Ya estaban todas en «${list.name}».'
        : '${n == 1 ? 'Se agregó 1 canción' : 'Se agregaron ${thousands(n)} canciones'} a «${list.name}».'
            '${rest > 0 ? ' ${thousands(rest)} ya estaban.' : ''}');
  }

  void _say(String text) {
    final ctx = mounted ? context : AppNavigator.context;
    if (ctx == null || !ctx.mounted) return;
    ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        SnackBar(persist: false, content: Text(text)));
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar todo lo guardado?'),
        content: const Text(
            'Se liberará el espacio. Tus favoritos y listas no se tocan.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Borrar', style: TextStyle(color: context.palette.redText))),
        ],
      ),
    );
    if (ok == true) await _dl.clear(mp3: widget.mp3);
  }

  Future<void> _claim(int n) async {
    final here = MusicModeService.general ? 'Pulso' : 'RockPlay IA';
    final other = MusicModeService.general ? 'RockPlay IA' : 'Pulso';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Dejar ${thousands(n)} solo en $here?'),
        content: Text(
            'Son canciones guardadas antes de separar por modo; hoy se ven en los dos. Dejarán de verse en $other. No se borra nada.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Dejar aquí')),
        ],
      ),
    );
    if (ok == true) await _dl.claimShared(mp3: widget.mp3);
  }

  /// Borrar deslizando: se esconde ya, pero el archivo se borra solo si
  /// no se toca «Deshacer».
  void _swipeDelete(OfflineEntry o) {
    _rebuild(() => _pendingDel.add(o.path));
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m
        .showSnackBar(SnackBar(
          persist: false,
          duration: const Duration(seconds: 5),
          content: Text('Se borrará «${o.song.title}».',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(label: 'Deshacer', onPressed: () {}),
        ))
        .closed
        .then((r) {
      if (r == SnackBarClosedReason.action) {
        if (mounted) _rebuild(() => _pendingDel.remove(o.path));
      } else {
        _dl.remove(o.song).whenComplete(() => _pendingDel.remove(o.path));
      }
    });
  }

}
