import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Başka uygulamadan "Şiraze ile aç" denerek gelen dosya.
class OpenedFile {
  const OpenedFile({required this.name, this.path});

  final String name;

  /// Yerel tarafın aldığı geçici kopya; alınamadıysa `null`.
  final String? path;
}

/// Android ve iOS'ta gelen EPUB dosyalarını yerel taraftan alır.
class OpenedFilesService {
  static const channel = MethodChannel('com.siraze.app/opened_files');

  static bool get supported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Yeni dosya gelince haber verir; dosyalar [take] ile alınır.
  void listen(VoidCallback? onOpened) {
    if (!supported) return;
    channel.setMethodCallHandler(
      onOpened == null
          ? null
          : (call) async {
              if (call.method == 'opened') onOpened();
            },
    );
  }

  /// Bekleyen dosyaları verir ve sırayı boşaltır.
  Future<List<OpenedFile>> take() async {
    if (!supported) return const [];
    try {
      final files = await channel.invokeListMethod<Map>('take');
      return [
        for (final file in files ?? const <Map>[])
          OpenedFile(
            name: file['name'] as String? ?? 'Kitap.epub',
            path: file['path'] as String?,
          ),
      ];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Kitaplığa alınan dosyanın geçici kopyasını siler.
  Future<void> discard(OpenedFile file) async {
    final path = file.path;
    if (path == null) return;
    try {
      await File(path).delete();
    } on FileSystemException {
      // Önbellekte kalırsa sistem temizler.
    }
  }
}
