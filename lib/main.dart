import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';
import 'services/hive_boxes.dart';

/// Gömülü yazı tiplerinin SIL OFL metinleri Ayarlar → Lisanslar'da görünür.
void _registerFontLicenses() {
  const fonts = {
    'Sofia Sans': 'sofiasans',
    'Sofia Sans Condensed': 'sofiasanscondensed',
    'Literata': 'literata',
    'Atkinson Hyperlegible Next': 'atkinsonhyperlegiblenext',
    'Amiri': 'amiri',
  };
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: name, value: file) in fonts.entries) {
      final text = await rootBundle.loadString('assets/fonts/OFL-$file.txt');
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicenses();
  await Hive.initFlutter();
  await HiveBoxes.openAll();
  runApp(const ProviderScope(child: EpubKutuphanesiApp()));
}
