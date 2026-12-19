import 'dart:io';
import 'dart:typed_data';

/// 移除CAF容器的预留free区块；音频包、编码参数、时间表均保持原字节。
/// 解析/写入失败时保留原文件，录音结束且文件已关闭后才调用。
Future<int> compactCaf(File file) async {
  final temp = File('${file.path}.compact');
  RandomAccessFile? source, output;
  var created = false, saved = 0;
  try {
    source = await file.open();
    final length = await source.length();
    final header = await source.read(8);
    if (header.length != 8 ||
        String.fromCharCodes(header.take(4)) != 'caff' ||
        header[4] != 0 ||
        header[5] != 1) {
      return 0;
    }
    output = await temp.open(mode: FileMode.write);
    created = true;
    await output.writeFrom(header);
    while (await source.position() < length) {
      final chunk = await source.read(12);
      if (chunk.length != 12) {
        throw const FormatException('Incomplete CAF chunk');
      }
      final kind = String.fromCharCodes(chunk.take(4));
      final size = ByteData.sublistView(chunk).getInt64(4, Endian.big);
      final remaining = length - await source.position();
      if (size < -1 || size > remaining || (size == -1 && kind != 'data')) {
        throw const FormatException('Invalid CAF chunk size');
      }
      if (kind == 'free' && size >= 0) {
        await source.setPosition(await source.position() + size);
        saved += size + 12;
        continue;
      }
      await output.writeFrom(chunk);
      var count = size < 0 ? remaining : size;
      while (count > 0) {
        final bytes = await source.read(count > 65536 ? 65536 : count);
        if (bytes.isEmpty) throw const FormatException('Incomplete CAF data');
        await output.writeFrom(bytes);
        count -= bytes.length;
      }
    }
    await source.close();
    source = null;
    await output.flush();
    await output.close();
    output = null;
    if (saved > 0) {
      await temp.rename(file.path);
      return saved;
    }
    return 0;
  } catch (_) {
    return 0;
  } finally {
    try {
      await source?.close();
      await output?.close();
      if (created && await temp.exists()) await temp.delete();
    } catch (_) {
      /* 原文件保留，不因优化失败阻断上传。 */
    }
  }
}
