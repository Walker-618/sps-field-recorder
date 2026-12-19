import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sps_mobile/caf_compact.dart';

List<int> chunk(String type, List<int> data, {bool indefinite = false}) {
  final size = ByteData(8)
    ..setInt64(0, indefinite ? -1 : data.length, Endian.big);
  return [...type.codeUnits, ...size.buffer.asUint8List(), ...data];
}

void main() {
  for (final indefinite in [false, true]) {
    test('CAF free区删除且音频与未知元数据原字节保留，indefinite=$indefinite', () async {
      final dir = await Directory.systemTemp.createTemp('orbis-caf-test');
      try {
        final header = [...'caff'.codeUnits, 0, 1, 0, 0];
        final meta = chunk('desc', List.generate(32, (i) => i));
        final unknown = chunk('info', [1, 3, 7, 9]);
        final audio = chunk('data', [
          0,
          0,
          0,
          0,
          1,
          4,
          9,
          16,
          25,
        ], indefinite: indefinite);
        final file = File('${dir.path}/sample.caf');
        await file.writeAsBytes([
          ...header,
          ...meta,
          ...chunk('free', List.filled(24000, 0)),
          ...unknown,
          ...audio,
        ]);
        expect(await compactCaf(file), 24012);
        expect(await file.readAsBytes(), [
          ...header,
          ...meta,
          ...unknown,
          ...audio,
        ]);
        expect(await compactCaf(file), 0);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  }
  test('损坏区块和其他格式保持原文件', () async {
    final dir = await Directory.systemTemp.createTemp('orbis-caf-invalid');
    try {
      for (final bytes in [
        [1, 2, 3, 4],
        [
          ...'caff'.codeUnits,
          0,
          1,
          0,
          0,
          ...'free'.codeUnits,
          0,
          0,
          0,
          0,
          0,
          0,
          100,
          0,
        ],
      ]) {
        final file = File('${dir.path}/sample.caf');
        await file.writeAsBytes(bytes);
        expect(await compactCaf(file), 0);
        expect(await file.readAsBytes(), bytes);
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
