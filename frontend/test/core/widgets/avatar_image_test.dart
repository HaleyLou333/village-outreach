import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/core/widgets/avatar_image.dart';

void main() {
  test('avatar decode fits physical display dimensions without upscaling', () {
    final bytes = Uint8List.fromList([1, 2, 3]);
    final provider = avatarImage(bytes, radius: 22, devicePixelRatio: 3);
    expect(provider.width, 132);
    expect(provider.height, 132);
    expect(provider.policy, ResizeImagePolicy.fit);
    expect(provider.allowUpscaling, isFalse);
    expect((provider.imageProvider as MemoryImage).bytes, same(bytes));
  });

  test('avatar decode dimensions are bounded', () {
    final bytes = Uint8List.fromList([1, 2, 3]);
    final large = avatarImage(bytes, radius: 1000, devicePixelRatio: 4);
    final small = avatarImage(bytes, radius: 0.01, devicePixelRatio: 1);
    expect(large.width, 512);
    expect(large.height, 512);
    expect(small.width, 1);
    expect(small.height, 1);
  });
}
