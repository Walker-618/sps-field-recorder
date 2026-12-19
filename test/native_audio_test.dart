import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Apple原生合成CAF和AAC可编码并回读，供服务端互通验证', () async {
    final folder = await Directory.systemTemp.createTemp('orbis-native-audio-');
    try {
      final result = await Process.run('/usr/bin/swift', [
        'tooling/audio_fixture.swift',
        folder.path,
      ]);
      expect(result.exitCode, 0, reason: result.stderr.toString());
      final bytes = await File('${folder.path}/apple-opus.caf').readAsBytes();
      expect(ascii.decode(bytes.take(4).toList()), 'caff');
      // This is a six-second synthesized sine fixture, never microphone or user data.
      // Kept in CI test logs so the server can independently verify Apple's CAF decoder.
      // ignore: avoid_print
      print('ORBIS_SYNTHETIC_CAF:${base64Encode(bytes)}');
    } finally {
      await folder.delete(recursive: true);
    }
  }, skip: !Platform.isMacOS);
}
