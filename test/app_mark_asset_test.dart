import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/widgets/widgets.dart';

/// The picture at the top of the navigation rail (decision D18).
///
/// The rail shows the app's own icon. It is a bundled file, so what can go wrong is
/// packaging, not a user's data: a variant missing from the folder, a variant of
/// the wrong size, a square picture standing in for the one with rounded corners,
/// a pubspec change that stops the variants being bundled. Each of those would
/// leave the rail with a soft, stretched or square-cornered logo and no error, so
/// each is checked here.
///
/// These are plain tests, not widget tests: decoding a picture is real
/// asynchronous work, and the widget tests' fake clock never lets it finish.

/// Each file of the mark and the pixel size it must have. The folder name is the
/// device pixel ratio the file is for, and the mark is drawn 40 logical pixels
/// square, so the size is 40 times the ratio.
const _files = {
  'assets/brand/app_mark.png': 40,
  'assets/brand/1.5x/app_mark.png': 60,
  'assets/brand/2.0x/app_mark.png': 80,
  'assets/brand/3.0x/app_mark.png': 120,
  'assets/brand/4.0x/app_mark.png': 160,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('every file of the mark', () {
    for (final entry in _files.entries) {
      test(
        '${entry.key} is ${entry.value} px square with rounded corners',
        () async {
          final data = await rootBundle.load(entry.key);
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(),
          );
          final frame = await codec.getNextFrame();
          final image = frame.image;
          addTearDown(() {
            image.dispose();
            codec.dispose();
          });

          expect(image.width, entry.value);
          expect(image.height, entry.value);

          final pixels = (await image.toByteData())!;
          int alphaAt(int x, int y) =>
              pixels.getUint8((y * image.width + x) * 4 + 3);
          // The tile arrives with its corners already cut: nothing is drawn in the
          // corner pixel, and the middle of each edge is solid.
          expect(
            alphaAt(0, 0),
            0,
            reason: 'the top left corner is transparent',
          );
          expect(alphaAt(image.width - 1, 0), 0, reason: 'top right');
          expect(alphaAt(0, image.height - 1), 0, reason: 'bottom left');
          expect(
            alphaAt(image.width - 1, image.height - 1),
            0,
            reason: 'bottom right',
          );
          expect(
            alphaAt(0, image.height ~/ 2),
            255,
            reason: 'the middle of the left edge is solid',
          );
          expect(
            alphaAt(image.width ~/ 2, image.height ~/ 2) > 0,
            isTrue,
            reason: 'the middle of the picture is drawn',
          );
        },
      );
    }
  });

  group('which file a device is given', () {
    // The ratios the redesign is checked at, and the file each should take:
    // the HR tablet (213 dpi), the emulator tablet at the boards' size (320 dpi),
    // a typical phone (420 dpi), and the nearest bigger and smaller ones.
    // A list of pairs, not a map: Dart does not allow a double as a constant map
    // key.
    final expected = <(double, String)>[
      (1.0, 'assets/brand/app_mark.png'),
      (213 / 160, 'assets/brand/1.5x/app_mark.png'),
      (1.5, 'assets/brand/1.5x/app_mark.png'),
      (2.0, 'assets/brand/2.0x/app_mark.png'),
      (2.625, 'assets/brand/3.0x/app_mark.png'),
      (3.0, 'assets/brand/3.0x/app_mark.png'),
      (4.0, 'assets/brand/4.0x/app_mark.png'),
    ];

    for (final (ratio, file) in expected) {
      test('$ratio takes $file', () async {
        final key = await const AssetImage(
          AzNavRail.markAsset,
        ).obtainKey(ImageConfiguration(devicePixelRatio: ratio));
        expect(key.name, file);
        // The file's own ratio, so that it is drawn 40 logical pixels across.
        expect(key.scale, _files[file]! / AzNavRail.markSize);
      });
    }
  });
}
