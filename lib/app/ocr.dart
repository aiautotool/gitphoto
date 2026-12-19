import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

Future<String> readPhotoText(AssetEntity asset) async {
  try {
    if (!await asset.isLocallyAvailable()) return 'Ảnh chưa có trên máy';
    final bytes = await asset.thumbnailDataWithSize(
      const ThumbnailSize.square(1600),
      quality: 94,
    );
    if (bytes != null) {
      final result = await const MethodChannel(
        'kcv/vision',
      ).invokeMethod<String>('ocr', bytes);
      if (result != null && await AssetEntity.fromId(asset.id) != null) {
        return result.trim().isEmpty ? 'Không tìm thấy văn bản' : result;
      }
    }
  } catch (_) {
    return 'Không thể đọc ảnh';
  }
  return 'Chưa thể nhận dạng văn bản';
}

void showPhotoText(BuildContext context, AssetEntity asset) {
  final result = readPhotoText(asset);
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: FutureBuilder<String>(
          future: result,
          builder: (_, s) => s.hasData
              ? SelectableText(s.data!)
              : const Center(child: CircularProgressIndicator()),
        ),
      ),
    ),
  );
}
