import 'dart:typed_data';

import 'package:campuscart/core/messages.dart';
import 'package:campuscart/widgets/photo_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('B3: photos are recognised by their content, not their name', () {
    String typeOf(List<int> bytes) => readPhoto(Uint8List.fromList(bytes)).type;
    expect(typeOf([0xFF, 0xD8, 0xFF, 0xE0]), 'image/jpeg');
    expect(typeOf([0x89, 0x50, 0x4E, 0x47]), 'image/png');
    expect(typeOf([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits]), 'image/webp');
    expect(() => typeOf('%PDF-1.7'.codeUnits), throwsA(isA<Refusal>()));
    expect(() => typeOf([]), throwsA(isA<Refusal>()));
  });
}
