import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../core/messages.dart';
import '../data/market.dart';
import '../core/words.dart';

/// Lets the person choose photos and makes them smaller, so that uploads are
/// quick and cheap: at most [longestSide] pixels on the longest side.
Future<List<NewPhoto>> choosePhotos({int limit = 1, double longestSide = 1600}) async {
  final picker = ImagePicker();
  final files = limit == 1
      ? [
          ?await picker.pickImage(
            source: ImageSource.gallery,
            maxWidth: longestSide,
            maxHeight: longestSide,
            imageQuality: 80,
            requestFullMetadata: false,
          ),
        ]
      : await picker.pickMultiImage(
          limit: limit,
          maxWidth: longestSide,
          maxHeight: longestSide,
          imageQuality: 80,
          requestFullMetadata: false,
        );
  return [for (final file in files.take(limit)) readPhoto(await file.readAsBytes())];
}

/// Looks at the first bytes, because a file name can lie about its type.
@visibleForTesting
NewPhoto readPhoto(Uint8List bytes) {
  bool startsWith(List<int> marks, [int from = 0]) =>
      bytes.length >= from + marks.length &&
      [for (var i = 0; i < marks.length; i++) bytes[from + i] == marks[i]].every((same) => same);

  final type = startsWith([0xFF, 0xD8, 0xFF])
      ? 'image/jpeg'
      : startsWith([0x89, 0x50, 0x4E, 0x47])
      ? 'image/png'
      : startsWith('RIFF'.codeUnits) && startsWith('WEBP'.codeUnits, 8)
      ? 'image/webp'
      : throw Refusal(tr('Use a JPG, PNG or WebP photo.'));
  return NewPhoto(bytes, type);
}
