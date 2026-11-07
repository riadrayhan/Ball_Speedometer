// Shared fakes for the video feature tests.

import 'dart:typed_data';

import 'package:ball_speedometer/models/video_info.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/speed_channel.dart';

/// A [FakeSpeedChannel] whose `videoOpen` reports [info] (frames and analysis
/// still come from the demo clip), and which can fail opens or single frames.
class ConfigurableVideoChannel extends FakeSpeedChannel {
  ConfigurableVideoChannel({this.info, this.openError, Set<int>? failingFrames})
      : failingFrames = failingFrames ?? <int>{},
        super(autoDeliver: false);

  /// Reported by [videoOpen]; null keeps the demo clip's info.
  VideoInfo? info;

  /// Thrown by [videoOpen] when set.
  Object? openError;

  /// Frame indices whose [videoFrame] call throws `decodeFailed`.
  final Set<int> failingFrames;

  /// Indices requested through [videoFrame], in order.
  final List<int> requestedFrames = <int>[];

  @override
  Future<VideoInfo> videoOpen(String path) async {
    final Object? error = openError;
    if (error != null) {
      calls.add('videoOpen');
      throw error;
    }
    final VideoInfo demo = await super.videoOpen(path);
    return info ?? demo;
  }

  @override
  Future<Uint8List> videoFrame(int index, {required int maxWidth}) {
    requestedFrames.add(index);
    if (failingFrames.contains(index)) {
      calls.add('videoFrame');
      return Future<Uint8List>.error(const SpeedChannelException('decodeFailed', 'test'));
    }
    return super.videoFrame(index, maxWidth: maxWidth);
  }
}

/// Clip metadata like a re-encoded slow-motion clip: no capture rate, 30 fps file.
const VideoInfo reencodedInfo = VideoInfo(
  frameCount: 480,
  durationMs: 16000,
  width: 1280,
  height: 720,
  rotation: 0,
  fileFps: 30,
  timeStretched: false,
  supported: true,
);
