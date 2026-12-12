part of '../settings_hub_screen.dart';

/// Copias de seguridad, fuentes de búsqueda y navegación de Ajustes.
extension _SettingsBackup on _SettingsHubScreenState {
  Future<void> _showBackup() async {
    var keys = false;
    final pass = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => DisposeWith([pass], child: StatefulBuilder(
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
                    style: TextStyle(color: context.palette.textDim, height: 1.4)),
                const SizedBox(height: 8),
                // Copia automática de Android en Google Drive (sin cuenta
                // propia ni servidor). La música guardada no va: pasaría el
                // tope de 25 MB y Google no guardaría nada.
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.cloud_done_outlined, size: 18, color: context.palette.textDim),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        'Además, si la copia de Google está activa en tu teléfono (Ajustes de Android › Google › Copia de seguridad), Android guarda esto mismo en tu Google Drive cada día, con Wi-Fi y cargando, y lo devuelve al instalar la app en otro teléfono. Las canciones guardadas no van a la nube: se vuelven a bajar.',
                        style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption, height: 1.4)),
                  ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Incluir las claves de IA'),
                  subtitle: Text('Van cifradas con una contraseña que eliges ahora.',
                      style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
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
      )),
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
              style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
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
    // Copias viejas: las claves venían sin cifrar. Solo se usan si el
    // usuario lo confirma (podría ser la copia de otra persona).
    var legacyKeys = false;
    if (sealed == null && BackupService.hasLegacyKeys(j)) {
      legacyKeys = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('¿Usar las claves de IA de la copia?'),
              content: const Text(
                  'Esta copia es de una versión vieja y trae claves de IA sin '
                  'cifrar. Úsalas solo si la copia es tuya: reemplazan las que '
                  'tienes ahora.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('No, conservar las mías')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Usarlas')),
              ],
            ),
          ) ??
          false;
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
      await BackupService.restore(j,
          merge: merge, keys: sealed, legacyKeys: legacyKeys);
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
    while (true) {
      if (!mounted) break;
      // Uno por intento: se libera al cerrarse cada diálogo.
      final c = TextEditingController();
      final pw = await showDialog<String>(
        context: context,
        builder: (d) => DisposeWith([c], child: AlertDialog(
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
        )),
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
}
