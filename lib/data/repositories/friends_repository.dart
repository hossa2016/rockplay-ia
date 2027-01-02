import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/band_feed.dart';
import '../../services/playback_ui.dart';
import '../../services/playlist_service.dart';
import '../../services/share_service.dart';
import '../../services/taste_blend.dart';

export '../../services/band_feed.dart' show BandNow;
export '../../services/taste_blend.dart' show Blend, FriendTaste;

/// «Con amigos»: mezclar gustos y ver qué suena en la banda.
abstract interface class FriendsRepository {
  // Mezcla de gustos.
  String? tasteCode(String text);
  FriendTaste? openTaste(String code);
  Future<void> shareMyTaste(String name);
  Future<Blend> blendWith(FriendTaste f);
  Future<int> saveList(String title, List<Song> songs);

  // La banda.
  ValueListenable<String?> get bandTopic;
  ValueListenable<bool> get bandOn;
  String get myName;
  String? bandCode(String text);
  Future<void> createBand(String name);
  Future<bool> joinBand(String code, String name);
  Future<void> leaveBand();
  Future<void> setBandOn(bool v);
  Future<void> setName(String name);
  Future<void> shareBand();
  Future<List<BandNow>> bandNow();
}

class AppFriendsRepository implements FriendsRepository {
  const AppFriendsRepository();

  BandFeed get _b => BandFeed.instance;

  @override
  String? tasteCode(String text) => TasteBlend.find(text);

  @override
  FriendTaste? openTaste(String code) => TasteBlend.unpack(code);

  @override
  Future<void> shareMyTaste(String name) async {
    final (artists, songs) = await TasteBlend.mine();
    final code = TasteBlend.pack(name, artists, songs);
    await ShareService.text(
        '¿Qué tan parecido es nuestro gusto? Abre esto con RockPlay '
        '(Compartir › RockPlay) y te sale el % y una lista de los dos:\n\n$code');
  }

  @override
  Future<Blend> blendWith(FriendTaste f) async {
    final (artists, songs) = await TasteBlend.mine();
    return TasteBlend.blend(artists, songs, f);
  }

  @override
  Future<int> saveList(String title, List<Song> songs) async {
    final p = await PlaylistService.instance.create(title);
    final n = await PlaylistService.instance.addMany(p.id, songs);
    PlaybackUi.instance.bumpLibrary();
    return n;
  }

  @override
  ValueListenable<String?> get bandTopic => _b.topic;

  @override
  ValueListenable<bool> get bandOn => _b.on;

  @override
  String get myName => _b.myName;

  @override
  String? bandCode(String text) => BandFeed.find(text);

  @override
  Future<void> createBand(String name) async {
    await _b.create(name);
  }

  @override
  Future<bool> joinBand(String code, String name) => _b.join(code, name);

  @override
  Future<void> leaveBand() => _b.leave();

  @override
  Future<void> setBandOn(bool v) => _b.setOn(v);

  @override
  Future<void> setName(String name) => _b.setName(name);

  @override
  Future<void> shareBand() async {
    final t = _b.topic.value;
    if (t == null) return;
    await ShareService.text(
        'Únete a la banda en RockPlay para ver qué estamos escuchando. '
        'Abre esto con RockPlay (Compartir › RockPlay):\n\n'
        '${BandFeed.codeFor(t)}');
  }

  @override
  Future<List<BandNow>> bandNow() => _b.fetch();
}

final friendsRepositoryProvider =
    Provider<FriendsRepository>((ref) => const AppFriendsRepository());
