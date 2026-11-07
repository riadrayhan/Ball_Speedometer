import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// Outcome of [VideoPicker.pick].
@immutable
class VideoPickResult {
  const VideoPickResult._(this.path, this.error);

  const VideoPickResult.picked(String path) : this._(path, null);

  const VideoPickResult.cancelled() : this._(null, null);

  const VideoPickResult.failed(String error) : this._(null, error);

  /// Local file path of the copied clip (metadata preserved byte-for-byte).
  final String? path;

  /// Picker error code (e.g. `photo_access_denied`), when it failed.
  final String? error;

  bool get isPicked => path != null;

  bool get isCancelled => path == null && error == null;
}

/// Picks a slow-motion clip with the Android Photo Picker (`image_picker`).
class VideoPicker {
  VideoPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker() {
    // image_picker_android only uses the system Photo Picker on the newest Android unless asked.
    // The Photo Picker (with its Play-services backport, declared in the manifest) hands over the
    // original file; the older chooser can return cloud or re-encoded copies whose frame timing
    // and slow-motion metadata are gone.
    final ImagePickerPlatform platform = ImagePickerPlatform.instance;
    if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
  }

  final ImagePicker _picker;

  /// Never throws.
  Future<VideoPickResult> pick() async {
    try {
      final XFile? file = await _picker.pickVideo(source: ImageSource.gallery);
      if (file == null) return const VideoPickResult.cancelled();
      return VideoPickResult.picked(file.path);
    } on PlatformException catch (e) {
      debugPrint('VideoPicker: ${e.code} ${e.message}');
      return VideoPickResult.failed(e.code);
    } catch (e) {
      debugPrint('VideoPicker: $e');
      return const VideoPickResult.failed('unknown');
    }
  }
}
