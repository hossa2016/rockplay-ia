import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/section_header.dart';
import 'data_viewmodel.dart';
import '../../widgets/liquid_glass.dart';

/// Ajustes de datos y caché.
class DataSettingsScreen extends ConsumerWidget {
  const DataSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(dataViewModelProvider);
    final p = st.prefs;
    final vm = ref.read(dataViewModelProvider.notifier);
    final repo = ref.read(dataRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: AppTitle('Almacenamiento y datos móviles')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: glassFill(context, context.palette.surface),
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              border: Border.all(color: glassEdge(context, context.palette.outline)),
            ),
            child: Row(children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('En uso: ${DataState.size(st.bytes)}',
                      maxLines: 1,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: AppType.body)),
                ),
              ),
              OutlinedButton(
                onPressed: vm.clearCache,
                child: const Text('Borrar caché'),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Text(
            'El caché guarda portadas y datos de artistas en tu teléfono para no '
            'bajarlos otra vez. No guarda música.',
            style: TextStyle(color: context.palette.textDim, height: 1.4),
          ),
          const SizedBox(height: 16),
          // Un solo control: cuánto espacio puede usar (antes eran 4 modos).
          Text('Espacio para guardar',
              style: const TextStyle(
                  fontWeight: FontWeight.w800, fontSize: AppType.body)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Nada'),
                selected: p.cacheMb == 0,
                onSelected: (_) => vm.setCache(0),
              ),
              for (final mb in repo.limitsMb)
                ChoiceChip(
                  label: Text(DataState.limitLabel(mb)),
                  selected: p.cacheMb == mb,
                  onSelected: (_) => vm.setCache(mb),
                ),
              ChoiceChip(
                label: const Text('Sin límite'),
                selected: p.cacheMb < 0,
                onSelected: (_) => vm.setCache(-1),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Cuando se llena, borra lo más viejo.',
              style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
          const SizedBox(height: 18),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Con datos móviles, no bajar portadas nuevas',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                'Las que ya están guardadas sí se ven. Las nuevas esperan al WiFi.',
                style: TextStyle(color: context.palette.textDim)),
            value: p.noMobileImages,
            onChanged: vm.setNoMobileImages,
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Con datos móviles, YouTube en calidad mínima',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                'Gasta unas 3 veces menos datos. El sonido puede perder un '
                'poco de nitidez. Con WiFi suena normal.',
                style: TextStyle(color: context.palette.textDim)),
            value: p.lowVideoMobile,
            onChanged: vm.setLowVideoMobile,
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Permitir la vista Video con datos móviles',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                'Apagado, con datos solo se ven Portada y Disco. Encendido, '
                'también Video: gasta bastante más mientras lo ves.',
                style: TextStyle(color: context.palette.textDim)),
            value: p.videoOnMobile,
            onChanged: vm.setVideoOnMobile,
          ),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Registro de canciones saltadas'),
            subtitle: Text('Motivo técnico de las últimas canciones que no sonaron.',
                style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
            onTap: () {
              final skipped = repo.skipped();
              showDialog<void>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Canciones saltadas'),
                content: SizedBox(
                  width: double.maxFinite,
                  child: skipped.isEmpty
                      ? const Text('Todavía no se ha saltado ninguna.')
                      : ListView(
                          shrinkWrap: true,
                          children: [
                            for (final e in skipped)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(e, style: const TextStyle(fontSize: AppType.caption)),
                              ),
                          ],
                        ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Cerrar')),
                ],
              ),
              );
            },
          ),
        ],
      ),
    );
  }
}
