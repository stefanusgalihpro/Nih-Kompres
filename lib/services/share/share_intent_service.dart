import 'package:flutter/services.dart';

class SharedFile {
  final String path;
  final String name;
  final String mime;

  const SharedFile({required this.path, required this.name, required this.mime});

  bool get isPdf => mime == 'application/pdf' || name.toLowerCase().endsWith('.pdf');
  bool get isImage => mime.startsWith('image/');
  bool get isWord =>
      mime == 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' ||
      mime == 'application/msword' ||
      name.toLowerCase().endsWith('.docx') ||
      name.toLowerCase().endsWith('.doc');
}

/// Berkas yang dibagikan dari aplikasi lain (Galeri, WhatsApp, File Manager).
class ShareIntentService {
  static const MethodChannel _channel = MethodChannel('com.nihkompress.app/share');

  /// Berkas yang membuka aplikasi ini (hanya dikembalikan sekali).
  Future<List<SharedFile>> takeInitialShare() async {
    try {
      final raw = await _channel.invokeListMethod<Map<dynamic, dynamic>>('takeInitialShare');
      return parse(raw ?? const []);
    } on MissingPluginException {
      return const [];
    }
  }

  /// Berkas yang dibagikan saat aplikasi sudah terbuka.
  void listen(void Function(List<SharedFile> files) onShared) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onShared' && call.arguments is List) {
        onShared(parse(call.arguments as List));
      }
    });
  }

  static List<SharedFile> parse(List<dynamic> raw) => [
        for (final item in raw)
          if (item is Map && item['path'] is String)
            SharedFile(
              path: item['path'] as String,
              name: item['name'] as String? ?? '',
              mime: item['mime'] as String? ?? '',
            ),
      ];
}
