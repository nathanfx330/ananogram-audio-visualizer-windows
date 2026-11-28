import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:ananogram_flutter/frame_exporter.dart';
import 'package:ananogram_flutter/soft_bake_pool.dart';
import 'package:ananogram_flutter/visualization.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestVisualization implements Visualization {
  @override
  String get name => 'GPU Export Test';

  @override
  void reset() {}

  @override
  void render(Canvas canvas, VizContext ctx) {
    canvas.drawRect(
      const Rect.fromLTWH(4, 4, 24, 24),
      Paint()..color = const Color(0xff00ff00),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleRate = 44100;
  const frameCount = 6;
  const fps = 30;
  final audio = Float32List(sampleRate * frameCount ~/ fps);
  late Directory workspace;
  late Directory originalDirectory;
  const source = 'audio with spaces.wav';

  setUpAll(() async {
    originalDirectory = Directory.current;
    workspace = Directory.systemTemp.createTempSync("ananogram's export test ");
    Directory.current = workspace;
    final result = await Process.run('ffmpeg', [
      '-v',
      'error',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:sample_rate=$sampleRate',
      '-t',
      '${frameCount / fps}',
      source,
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  });

  tearDownAll(() {
    Directory.current = originalDirectory;
    workspace.deleteSync(recursive: true);
  });

  final cpu = buildVisualizations().first;
  final formats = {
    'CPU ProRes 4444': (cpu, VideoExportFormat.proresAlpha),
    'CPU H.264 with matte': (cpu, VideoExportFormat.lumaMatte),
    'GPU H.264': (_TestVisualization(), VideoExportFormat.h264SolidBlack),
  };

  for (final entry in formats.entries) {
    for (final useStdin in [true, if (!Platform.isWindows) false]) {
      final transport = useStdin ? 'stdin' : 'FIFO';
      test(
        '${entry.key} via $transport renders all frames and muxes audio',
        () async {
          final result = await FrameExporter.export(
            viz: entry.value.$1,
            audio: audio,
            sampleRate: sampleRate,
            durationSec: frameCount / fps,
            sourcePath: source,
            dampening: 0.5,
            settings: WaveformSettings.defaults(),
            fps: fps,
            width: 64,
            height: 64,
            format: entry.value.$2,
            workerCount: 2,
            pipeFramesThroughStdin: useStdin,
          );
          expect(result.success, isTrue, reason: result.error);
          expect(result.framesWritten, frameCount);
          expect(File('${result.outputPath}.json').existsSync(), isTrue);

          final probe = await Process.run('ffprobe', [
            '-v',
            'error',
            '-count_frames',
            '-show_entries',
            'stream=codec_type,nb_read_frames',
            '-of',
            'json',
            result.outputPath,
          ]);
          expect(probe.exitCode, 0, reason: '${probe.stderr}');
          final streams =
              (jsonDecode(probe.stdout as String) as Map)['streams'] as List;
          expect(streams, _containsStream('video', frames: '$frameCount'));
          expect(streams, _containsStream('audio'));
          if (entry.value.$2 == VideoExportFormat.lumaMatte) {
            expect(
              File('export/audio_with_spaces_matte.mp4').lengthSync(),
              greaterThan(0),
            );
          }
        },
      );
    }
  }

  test(
    'stdin workers stream parallel FFmpeg segments and cancel cleanly',
    () async {
      final pool = SoftBakePool(
        width: 64,
        height: 64,
        fps: fps,
        totalFrames: frameCount,
        vizName: cpu.name,
        audio: audio,
        sampleRate: sampleRate,
        dampening: 0.5,
        settings: WaveformSettings.defaults(),
        workDir: workspace.path,
        tag: 'stdin_test',
        workerCount: 2,
        progressIntervalMs: 0,
        useStdin: true,
      );

      List<String> segmentArgs(String input, String output, int frames) => [
        '-y',
        '-v',
        'error',
        '-nostdin',
        '-f',
        'rawvideo',
        '-pix_fmt',
        'rgba',
        '-s',
        '64x64',
        '-framerate',
        '$fps',
        '-i',
        input,
        '-frames:v',
        '$frames',
        '-c:v',
        'ffv1',
        '-threads',
        '1',
        output,
      ];

      final result = await pool.run(
        buildSegmentArgs: segmentArgs,
        isCancelled: () => false,
      );
      expect(result.success, isTrue, reason: result.error);
      expect(result.framesWritten, frameCount);
      expect(result.segmentPaths, hasLength(2));
      for (final path in result.segmentPaths) {
        expect(File(path).lengthSync(), greaterThan(0));
        File(path).deleteSync();
      }

      bool cancel = false;
      final cancelled = await pool.run(
        buildSegmentArgs: segmentArgs,
        isCancelled: () => cancel,
        onStatus: (_) => cancel = true,
      );
      expect(cancelled.cancelled, isTrue, reason: cancelled.error);
      for (final path in result.segmentPaths) {
        expect(File(path).existsSync(), isFalse);
      }
    },
  );
}

Matcher _containsStream(String codecType, {String? frames}) => contains(
  allOf([
    containsPair('codec_type', codecType),
    if (frames != null) containsPair('nb_read_frames', frames),
  ]),
);
