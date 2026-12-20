import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/data_repository.dart';

export '../../data/repositories/data_repository.dart'
    show DataRepository, DataPrefs, dataRepositoryProvider;

@immutable
class DataState {
  final DataPrefs prefs;
  final int bytes;
  const DataState({this.prefs = const DataPrefs(), this.bytes = 0});

  /// «812 KB» o «3,4 MB».
  static String size(int b) {
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  static String limitLabel(int mb) => mb >= 1000 ? '1 GB' : '$mb MB';
}

class DataViewModel extends Notifier<DataState> {
  DataRepository get _repo => ref.read(dataRepositoryProvider);

  @override
  DataState build() {
    ref.watch(dataRepositoryProvider);
    unawaited(_refresh(loadPrefs: true));
    return const DataState();
  }

  Future<void> _refresh({bool loadPrefs = false}) async {
    final p = loadPrefs ? await _repo.load() : state.prefs;
    final b = await _repo.sizeBytes();
    if (ref.mounted) state = DataState(prefs: p, bytes: b);
  }

  Future<void> _set(DataPrefs p, {bool video = false}) async {
    state = DataState(prefs: p, bytes: state.bytes);
    await _repo.save(p, video: video);
    await _refresh();
  }

  Future<void> setCache(int mb) => _set(state.prefs.copyWith(cacheMb: mb));
  Future<void> setNoMobileImages(bool v) =>
      _set(state.prefs.copyWith(noMobileImages: v));
  Future<void> setLowVideoMobile(bool v) =>
      _set(state.prefs.copyWith(lowVideoMobile: v), video: true);
  Future<void> setVideoOnMobile(bool v) =>
      _set(state.prefs.copyWith(videoOnMobile: v), video: true);

  Future<void> clearCache() async {
    await _repo.clearCache();
    await _refresh();
  }
}

final dataViewModelProvider =
    NotifierProvider.autoDispose<DataViewModel, DataState>(DataViewModel.new);
