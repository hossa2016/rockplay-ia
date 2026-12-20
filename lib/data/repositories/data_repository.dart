import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/block_service.dart';
import '../../services/data_saver.dart';

/// Ajustes de almacenamiento y datos móviles.
@immutable
class DataPrefs {
  /// Espacio para el caché en MB: 0 = nada, -1 = sin límite.
  final int cacheMb;
  final bool noMobileImages;
  final bool lowVideoMobile;
  final bool videoOnMobile;
  const DataPrefs({
    this.cacheMb = 250,
    this.noMobileImages = false,
    this.lowVideoMobile = false,
    this.videoOnMobile = false,
  });

  DataPrefs copyWith(
          {int? cacheMb, bool? noMobileImages, bool? lowVideoMobile, bool? videoOnMobile}) =>
      DataPrefs(
        cacheMb: cacheMb ?? this.cacheMb,
        noMobileImages: noMobileImages ?? this.noMobileImages,
        lowVideoMobile: lowVideoMobile ?? this.lowVideoMobile,
        videoOnMobile: videoOnMobile ?? this.videoOnMobile,
      );
}

abstract interface class DataRepository {
  /// Límites que se pueden elegir, en MB.
  List<int> get limitsMb;
  Future<DataPrefs> load();

  /// Guarda y recorta el caché al nuevo límite. [video]: cambió algo de la
  /// calidad del video y hay que revisarla ya.
  Future<void> save(DataPrefs p, {bool video = false});
  Future<int> sizeBytes();
  Future<void> clearCache();

  /// Motivo técnico de lo saltado en esta sesión.
  List<String> skipped();
}

class AppDataRepository implements DataRepository {
  const AppDataRepository();
  DataSaver get _ds => DataSaver.instance;

  @override
  List<int> get limitsMb => DataSaver.limitsMb;

  @override
  Future<DataPrefs> load() async {
    await _ds.load();
    return DataPrefs(
      cacheMb: switch (_ds.mode) {
        CacheMode.off => 0,
        CacheMode.unlimited => -1,
        CacheMode.limit || CacheMode.favorites => _ds.limitMb,
      },
      noMobileImages: _ds.noMobileImages,
      lowVideoMobile: _ds.lowVideoMobile,
      videoOnMobile: _ds.videoOnMobile,
    );
  }

  @override
  Future<void> save(DataPrefs p, {bool video = false}) async {
    if (p.cacheMb == 0) {
      _ds.mode = CacheMode.off;
    } else if (p.cacheMb < 0) {
      _ds.mode = CacheMode.unlimited;
    } else {
      // «Favoritos» era un modo viejo con límite: se respeta mientras no
      // cambie el tamaño.
      if (!(_ds.mode == CacheMode.favorites && _ds.limitMb == p.cacheMb)) {
        _ds.mode = CacheMode.limit;
      }
      _ds.limitMb = p.cacheMb;
    }
    _ds.noMobileImages = p.noMobileImages;
    _ds.lowVideoMobile = p.lowVideoMobile;
    _ds.videoOnMobile = p.videoOnMobile;
    await _ds.save();
    await _ds.prune();
    if (video) await _ds.checkVideoSize();
  }

  @override
  Future<int> sizeBytes() => _ds.sizeBytes();

  @override
  Future<void> clearCache() => _ds.clear();

  @override
  List<String> skipped() => List.of(SkipLog.entries);
}

final dataRepositoryProvider =
    Provider<DataRepository>((ref) => const AppDataRepository());
