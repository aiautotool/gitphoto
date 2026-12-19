import 'upload_priority.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:archive/archive_io.dart' as zip;
import 'backup.dart';

typedef TakeoutMedia = ({
  String name,
  String type,
  String created,
  String path,
});

String? photoType(String path) {
  final p = path.split('/');
  if (p.length < 4 ||
      p.first != 'Takeout' ||
      !{'Google Photos', 'Google Ảnh', 'Google Fotos'}.contains(p[1]) ||
      p.any(
        (v) =>
            v.isEmpty ||
            v == '.' ||
            v == '..' ||
            v.contains('\\') ||
            v.contains('\x00'),
      )) {
    return null;
  }
  final ext = p.last.split('.').last.toLowerCase();
  if ({
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'heic',
    'heif',
    'avif',
    'dng',
    'tiff',
    'tif',
    'bmp',
    'raw',
    'cr2',
    'nef',
    'arw',
  }.contains(ext)) {
    return 'image';
  }
  if ({
    'mp4',
    'mov',
    'm4v',
    'avi',
    'mpg',
    'mpeg',
    '3gp',
    'mkv',
    'webm',
    'mts',
    'm2ts',
  }.contains(ext)) {
    return 'video';
  }
  return null;
}

DateTime _date(zip.Archive archive, zip.ArchiveFile item) {
  for (final suffix in ['.supplemental-metadata.json', '.json']) {
    final meta = archive.findFile(item.name + suffix);
    if (meta == null ||
        meta.size > 1024 * 1024 ||
        !meta.isFile ||
        meta.isSymbolicLink) {
      continue;
    }
    try {
      final data = jsonDecode(utf8.decode(meta.readBytes()!));
      final seconds = int.parse(data['photoTakenTime']['timestamp'].toString());
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
    } catch (_) {}
  }
  return item.lastModDateTime.toUtc();
}

void _worker((SendPort, String, String, int) args) async {
  final (send, path, dir, skip) = args;
  final control = ReceivePort();
  final next = StreamIterator<dynamic>(control);
  zip.InputFileStream? input;
  try {
    input = zip.InputFileStream(path);
    final archive = zip.ZipDecoder().decodeStream(input, verify: true);
    final items = archive
        .where(
          (e) => e.isFile && !e.isSymbolicLink && photoType(e.name) != null,
        )
        .toList();
    if (items.isEmpty) throw const FormatException();
    // UTC keeps the same cursor order across device timezone changes.
    final priority = Map<zip.ArchiveFile, UploadPriority>.identity();
    for (final item in items) {
      priority[item] = UploadPriority(
        _date(archive, item),
        item.size,
        item.name,
      );
    }
    items.sort((a, b) => priority[a]!.compareTo(priority[b]!));
    final oversized = items
        .where(
          (e) =>
              exceedsUploadLimit(e.size, video: photoType(e.name) == 'video'),
        )
        .length;
    items.removeWhere(
      (e) => exceedsUploadLimit(e.size, video: photoType(e.name) == 'video'),
    );
    if (skip < 0 || skip > items.length) throw const FormatException();
    for (final item in items.skip(skip)) {
      if (item.size <= 0 || item.crc32 == null) {
        throw const FormatException();
      }
      final name = item.name.split('/').last;
      final dest = '$dir/media.${name.split('.').last.toLowerCase()}';
      final out = zip.OutputFileStream(dest);
      try {
        item.writeContent(out);
      } finally {
        out.closeSync();
      }
      if (File(dest).lengthSync() != item.size) throw const FormatException();
      final TakeoutMedia media = (
        name: name,
        type: photoType(item.name)!,
        created: priority[item]!.date.toIso8601String(),
        path: dest,
      );
      send.send((control.sendPort, media, items.length));
      if (!await next.moveNext()) return;
    }
    send.send(oversized);
  } catch (_) {
    send.send(false);
  } finally {
    input?.closeSync();
    control.close();
  }
}

Future<int> readTakeout(
  String path,
  Future<void> Function(TakeoutMedia, int) consume, {
  int skip = 0,
}) async {
  final dir = await Directory.systemTemp.createTemp('kcv-google-');
  final port = ReceivePort();
  Isolate? worker;
  try {
    worker = await Isolate.spawn(
      _worker,
      (port.sendPort, path, dir.path, skip),
      onExit: port.sendPort,
      onError: port.sendPort,
    );
    await for (final msg in port) {
      if (msg is int) return msg;
      if (msg is! (SendPort, TakeoutMedia, int)) throw const FormatException();
      await consume(msg.$2, msg.$3);
      await File(msg.$2.path).delete();
      msg.$1.send(true);
    }
    throw const FormatException();
  } finally {
    worker?.kill(priority: Isolate.immediate);
    port.close();
    await dir.delete(recursive: true);
  }
}
