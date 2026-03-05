import 'dart:typed_data';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

class StorageService {
  final _client = SupabaseConfig.client;
  static const _bucket = 'product-images';

  /// Upload image file and return public URL
  Future<String> uploadProductImage(Uint8List imageBytes, String extension) async {
    final fileName = '${const Uuid().v4()}$extension';

    await _client.storage.from(_bucket).uploadBinary(
          fileName,
          imageBytes,
          fileOptions: const FileOptions(
            cacheControl: '3600',
            upsert: false,
          ),
        );

    final publicUrl = _client.storage.from(_bucket).getPublicUrl(fileName);
    return publicUrl;
  }

  /// Delete image from storage
  Future<void> deleteProductImage(String imageUrl) async {
    try {
      final uri = Uri.parse(imageUrl);
      final pathSegments = uri.pathSegments;
      final bucketIndex = pathSegments.indexOf('product-images');
      if (bucketIndex != -1 && bucketIndex + 1 < pathSegments.length) {
        final filePath = pathSegments.sublist(bucketIndex + 1).join('/');
        await _client.storage.from(_bucket).remove([filePath]);
      }
    } catch (_) {
      // Silently fail if image deletion fails
    }
  }
}
