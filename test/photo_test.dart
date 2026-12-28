import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:campuscart/core/messages.dart';
import 'package:campuscart/widgets/photo_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// A slow phone: the photos come only when the test completes [photos].
class SlowPicker extends ImagePickerPlatform {
  final photos = Completer<List<XFile>>();

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => (await photos.future).firstOrNull;

  @override
  Future<List<XFile>> getMultiImageWithOptions({MultiImagePickerOptions options = const MultiImagePickerOptions()}) =>
      photos.future;
}

final onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  test('B3: photos are recognised by their content, not their name', () {
    String typeOf(List<int> bytes) => readPhoto(Uint8List.fromList(bytes)).type;
    expect(typeOf([0xFF, 0xD8, 0xFF, 0xE0]), 'image/jpeg');
    expect(typeOf([0x89, 0x50, 0x4E, 0x47]), 'image/png');
    expect(typeOf([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits]), 'image/webp');
    expect(() => typeOf('%PDF-1.7'.codeUnits), throwsA(isA<Refusal>()));
    expect(() => typeOf([]), throwsA(isA<Refusal>()));
  });

  for (final (page, add, send) in [
    ('/me/edit', 'Add a photo', 'Save profile'),
    ('/sell', 'Add photos', 'Put on sale'),
  ]) {
    testWidgets('U2, S1: $page waits for a slow photo before it can be sent', (tester) async {
      final picker = ImagePickerPlatform.instance = SlowPicker();
      await openApp(tester, FakeMarket(), FakeSession.member(), start: page);
      bool canSend() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, send)).onPressed != null;
      expect(canSend(), isTrue);

      await tap(tester, find.text(add));
      expect(canSend(), isFalse);

      picker.photos.complete([XFile.fromData(onePixel)]);
      await settle(tester);
      expect(canSend(), isTrue);
      expect(find.text(add), findsNothing, reason: 'the photo is there');
    });
  }
}
