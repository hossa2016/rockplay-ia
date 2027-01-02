import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_navigator.dart';
import '../../theme/app_theme.dart';
import '../../widgets/player_route.dart';
import 'riff_viewmodel.dart';
import '../../widgets/state_views.dart';
import '../../widgets/liquid_glass.dart';

/// Árbol del riff: de quién viene el sonido de un artista y a quién influyó,
/// con un mix «de raíces» o «de herederos».
class RiffTreeScreen extends ConsumerStatefulWidget {
  final String artist;
  const RiffTreeScreen({super.key, required this.artist});

  @override
  ConsumerState<RiffTreeScreen> createState() => _RiffTreeScreenState();
}

class _RiffTreeScreenState extends ConsumerState<RiffTreeScreen> {
  RiffActions get _act => ref.read(riffActionsProvider);

  Future<void> _mix(String label, List<RiffLink> l) async {
    if (l.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Armando el mix $label…')));
    final songs = await _act.mix(widget.artist, l);
    if (songs.isEmpty) return;
    nowSource.value = RiffLogic.source(widget.artist, label);
    await _act.play(songs);
  }

  Widget _branch(String title, List<RiffLink> l, IconData icon, String mixLabel) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(icon, color: context.palette.amber),
        const SizedBox(width: 8),
        Expanded(
            child: Text(title,
                style: context.type.oswald(20).copyWith(color: AppColors.text))),
        if (l.isNotEmpty)
          TextButton.icon(
              onPressed: () => _mix(mixLabel, l),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Mix $mixLabel')),
      ]),
      if (l.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('Sin datos confiables.',
              style: TextStyle(color: context.palette.textDim)),
        ),
      for (final e in l)
        GlassRow(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), child: ListTile(
          contentPadding: const EdgeInsets.only(left: 8),
          title: Text(e.artist, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: e.why.isEmpty
              ? null
              : Text(e.why, style: TextStyle(color: context.palette.textDim)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => AppNavigator.openArtist(context, e.artist),
        )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(riffTreeProvider(widget.artist));
    final t = a.value;
    return Scaffold(
      appBar: AppBar(title: Text('Árbol del riff · ${widget.artist}')),
      body: a.isLoading
          ? const SkeletonList()
          : (t == null || t.isEmpty)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        'No pude armar el árbol ahora (hace falta la IA). Inténtalo más tarde.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.palette.textDim)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    _branch('Raíces: de dónde viene', t.roots,
                        Icons.park_rounded, 'de raíces'),
                    const SizedBox(height: 8),
                    Center(
                      child: Chip(
                        avatar: Icon(Icons.graphic_eq_rounded, color: context.palette.amber),
                        label: Text(widget.artist,
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _branch('Herederos: a quién influyó', t.heirs,
                        Icons.call_split_rounded, 'de herederos'),
                    const SizedBox(height: 12),
                    Text(
                        'Relaciones sugeridas por IA. Cada artista se verificó en Deezer; las razones no las revisó una persona.',
                        style: TextStyle(
                            color: context.palette.textFaint, fontSize: AppType.caption)),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _act.regenerate(widget.artist),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Regenerar'),
                      ),
                    ),
                  ],
                ),
    );
  }
}
