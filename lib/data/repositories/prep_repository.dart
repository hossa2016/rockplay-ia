import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/concert_night.dart';
import '../../services/concert_service.dart';
import '../../services/habit_reminders.dart';
import '../../services/setlist_service.dart';

export '../../services/concert_night.dart' show SetlistBet, BetScore, Stamp;
export '../../services/concert_service.dart' show Concert;
export '../../services/setlist_service.dart' show SetlistResult, SetlistSong;

/// Todo lo que «Prepárate» (setlist probable, quiniela, pasaporte) necesita
/// de fuera.
abstract class PrepRepository {
  Future<SetlistResult> probable(String band);
  List<Song> toSongs(String band, List<SetlistSong> songs);

  Future<Set<String>> mastered(String band, List<SetlistSong> songs);
  Future<void> setMarked(String band, String title, bool v);

  Future<SetlistBet?> bet(String band, DateTime date);

  /// Guarda la quiniela y programa el recordatorio de la noche.
  Future<void> saveBet(String band, DateTime date, SetlistBet b);

  Future<List<String>?> actualSetlist(String band, DateTime date, String city);
  BetScore score(SetlistBet b, List<String> actual);

  Future<bool> stamped(String band, DateTime date);
  Future<void> stamp(Stamp s);
  String day(DateTime d);

  Future<List<(String, SetlistBet)>> friends(String band, DateTime date);
  Future<void> addFriend(String band, DateTime date, String name, SetlistBet b);
  String betCode(SetlistBet b, String name, String band, DateTime? date);
  (String, SetlistBet)? parseCode(String code);
}

class AppPrepRepository implements PrepRepository {
  @override
  Future<SetlistResult> probable(String band) => SetlistService.probable(band);
  @override
  List<Song> toSongs(String band, List<SetlistSong> songs) =>
      SetlistService.toSongs(band, songs);
  @override
  Future<Set<String>> mastered(String band, List<SetlistSong> songs) =>
      ConcertNight.mastered(band, songs);
  @override
  Future<void> setMarked(String band, String title, bool v) =>
      ConcertNight.setMarked(band, title, v);
  @override
  Future<SetlistBet?> bet(String band, DateTime date) =>
      ConcertNight.bet(band, date);
  @override
  Future<void> saveBet(String band, DateTime date, SetlistBet b) async {
    await ConcertNight.saveBet(band, date, b);
    await HabitReminders.schedule();
  }

  @override
  Future<List<String>?> actualSetlist(String band, DateTime date, String city) =>
      ConcertNight.actualSetlist(band, date, city: city);
  @override
  BetScore score(SetlistBet b, List<String> actual) =>
      ConcertNight.score(b, actual);
  @override
  Future<bool> stamped(String band, DateTime date) =>
      ConcertNight.stamped(band, date);
  @override
  Future<void> stamp(Stamp s) => ConcertNight.stamp(s);
  @override
  String day(DateTime d) => ConcertNight.day(d);
  @override
  Future<List<(String, SetlistBet)>> friends(String band, DateTime date) =>
      ConcertNight.friends(band, date);
  @override
  Future<void> addFriend(
          String band, DateTime date, String name, SetlistBet b) =>
      ConcertNight.addFriend(band, date, name, b);
  @override
  String betCode(SetlistBet b, String name, String band, DateTime? date) =>
      ConcertNight.betCode(b, name, band: band, date: date);
  @override
  (String, SetlistBet)? parseCode(String code) => ConcertNight.parseCode(code);
}

final prepRepositoryProvider =
    Provider<PrepRepository>((ref) => AppPrepRepository());
