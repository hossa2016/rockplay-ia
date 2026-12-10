import 'package:flutter/material.dart';

import '../services/mix_service.dart';
import '../services/playback_service.dart';
import '../services/rock_history.dart';
import '../theme/app_theme.dart';
import '../widgets/player_route.dart';
import 'artist_screen.dart';

/// Árbol del riff: de quién viene el sonido de un artista y a quién influyó,
/// con un mix «de raíces» o «de herederos».
class RiffTreeScreen extends StatefulWidget {
  final String artist;
  const RiffTreeScreen({super.key, required this.artist});

  @override
  State<RiffTreeScreen> createState() => _RiffTreeScreenState();
}

class _RiffTreeScreenState extends State<RiffTreeScreen> {
  RiffTree? _t;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    RockHistory.tree(widget.artist).then((t) {
      if (mounted) {
        setState(() {
          _t = t;
          _loading = false;
        });
      }
    });
  }

  Future<void> _mix(String label, List<RiffLink> l) async {
    final names = [for (final e in l) e.artist];
    if (names.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Armando el mix $label…')));
    final songs = await MixService.buildMix(
            [...names, widget.artist], pick: 30, perArtist: 3, keepOrder: true)
        .last;
    if (songs.isEmpty) return;
    nowSource.value = 'Árbol del riff · ${widget.artist} ($label)';
    await PlaybackService.instance.playQueue(songs, 0);
  }

  Widget _branch(String title, List<RiffLink> l, IconData icon, String mixLabel) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(icon, color: AppColors.amber),
        const SizedBox(width: 8),
        Expanded(
            child: Text(title,
                style: AppType.oswald(20).copyWith(color: AppColors.text))),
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
              style: TextStyle(color: AppColors.textDim)),
        ),
      for (final e in l)
        ListTile(
          contentPadding: const EdgeInsets.only(left: 8),
          title: Text(e.artist, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: e.why.isEmpty
              ? null
              : Text(e.why, style: TextStyle(color: AppColors.textDim)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ArtistScreen(name: e.artist))),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(title: Text('Árbol del riff · ${widget.artist}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (t == null || t.isEmpty)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        'No pude armar el árbol ahora (hace falta la IA). Inténtalo más tarde.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textDim)),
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
                        avatar: Icon(Icons.graphic_eq_rounded, color: AppColors.amber),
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
                            color: AppColors.textFaint, fontSize: AppType.caption)),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          await RockHistory.forgetTree(widget.artist);
                          if (!mounted) return;
                          setState(() => _loading = true);
                          final t = await RockHistory.tree(widget.artist);
                          if (mounted) {
                            setState(() {
                              _t = t;
                              _loading = false;
                            });
                          }
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Regenerar'),
                      ),
                    ),
                  ],
                ),
    );
  }
}
