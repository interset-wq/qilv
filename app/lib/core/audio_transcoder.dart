import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

/// Audio format conversion backed by the libmpv instance already bundled with
/// media_kit. Conversion runs in a background isolate so the UI stays smooth.
class AudioTranscoder {
  const AudioTranscoder();

  static const supportedFormats = ['m4a', 'mp3', 'flac'];

  /// Formats the current platform can encode. Android uses the native AAC
  /// MediaCodec pipeline; desktop platforms use the bundled libmpv encoders.
  static List<String> get platformFormats =>
      Platform.isAndroid ? const ['m4a'] : supportedFormats;

  static const MethodChannel _androidChannel = MethodChannel('qilv/android');

  Future<void> convert({
    required String inputPath,
    required String outputPath,
    required String format,
    int bitrateKbps = 192,
  }) async {
    final normalized = format.trim().toLowerCase();
    if (!supportedFormats.contains(normalized)) {
      throw ArgumentError.value(format, 'format', 'Unsupported target format');
    }
    if (Platform.isAndroid) {
      if (normalized != 'm4a') {
        throw UnsupportedError('Android 当前仅支持转换为 M4A (AAC)');
      }
      await _androidChannel.invokeMethod<bool>('transcodeToM4a', {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'bitrateKbps': bitrateKbps,
      });
      final converted = File(outputPath);
      if (!await converted.exists() || await converted.length() == 0) {
        throw StateError('转换后的音频文件为空');
      }
      return;
    }
    final request = _EncodeRequest(
      inputPath: inputPath,
      outputPath: outputPath,
      format: normalized,
      bitrateKbps: bitrateKbps,
    );
    await Isolate.run(() => _runEncode(request));
  }
}

class _EncodeRequest {
  const _EncodeRequest({
    required this.inputPath,
    required this.outputPath,
    required this.format,
    required this.bitrateKbps,
  });

  final String inputPath;
  final String outputPath;
  final String format;
  final int bitrateKbps;
}

typedef _MpvCreateC = Pointer<Void> Function();
typedef _MpvCreateD = Pointer<Void> Function();
typedef _MpvSetOptionC = Int32 Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);
typedef _MpvSetOptionD = int Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);
typedef _MpvInitializeC = Int32 Function(Pointer<Void>);
typedef _MpvInitializeD = int Function(Pointer<Void>);
typedef _MpvCommandC = Int32 Function(Pointer<Void>, Pointer<Pointer<Utf8>>);
typedef _MpvCommandD = int Function(Pointer<Void>, Pointer<Pointer<Utf8>>);
typedef _MpvWaitEventC = Pointer<_MpvEvent> Function(Pointer<Void>, Double);
typedef _MpvWaitEventD = Pointer<_MpvEvent> Function(Pointer<Void>, double);
typedef _MpvDestroyC = Void Function(Pointer<Void>);
typedef _MpvDestroyD = void Function(Pointer<Void>);

final class _MpvEvent extends Struct {
  @Int32()
  external int eventId;
  @Int32()
  external int error;
}

DynamicLibrary _openMpv() {
  final candidates = Platform.isWindows
      ? const ['libmpv-2.dll', 'mpv-2.dll', 'mpv-1.dll']
      : Platform.isMacOS
      ? const ['Mpv.framework/Mpv', 'libmpv.dylib', 'libmpv.2.dylib']
      : const ['libmpv.so', 'libmpv.so.2', 'libmpv.so.1'];
  Object? lastError;
  for (final name in candidates) {
    try {
      return DynamicLibrary.open(name);
    } catch (error) {
      lastError = error;
    }
  }
  throw StateError('无法加载音频编码组件：$lastError');
}

Future<void> _runEncode(_EncodeRequest request) async {
  final output = File(request.outputPath);
  if (await output.exists()) await output.delete();
  final lib = _openMpv();
  final create = lib.lookupFunction<_MpvCreateC, _MpvCreateD>('mpv_create');
  final setOption = lib.lookupFunction<_MpvSetOptionC, _MpvSetOptionD>(
    'mpv_set_option_string',
  );
  final initialize = lib.lookupFunction<_MpvInitializeC, _MpvInitializeD>(
    'mpv_initialize',
  );
  final command = lib.lookupFunction<_MpvCommandC, _MpvCommandD>('mpv_command');
  final waitEvent = lib.lookupFunction<_MpvWaitEventC, _MpvWaitEventD>(
    'mpv_wait_event',
  );
  final destroy = lib.lookupFunction<_MpvDestroyC, _MpvDestroyD>(
    'mpv_terminate_destroy',
  );

  final handle = create();
  if (handle == nullptr) {
    throw StateError('无法创建音频编码任务');
  }
  final allocatedStrings = <Pointer<Utf8>>[];
  Pointer<Utf8> alloc(String value) {
    final pointer = value.toNativeUtf8();
    allocatedStrings.add(pointer);
    return pointer;
  }

  try {
    final containerFormat = switch (request.format) {
      'm4a' => 'mp4',
      'mp3' => 'mp3',
      _ => 'flac',
    };
    final options = <String, String>{
      'o': request.outputPath,
      'of': containerFormat,
      'ao': 'null',
      'vo': 'null',
      'terminal': 'no',
      if (request.format == 'm4a') 'oac': 'aac',
      if (request.format == 'flac') 'oac': 'flac',
      if (request.format == 'm4a' || request.format == 'mp3')
        'oacopts': 'b=${request.bitrateKbps}k',
    };
    for (final entry in options.entries) {
      final result = setOption(handle, alloc(entry.key), alloc(entry.value));
      if (result < 0) {
        throw StateError('设置编码参数失败：${entry.key} ($result)');
      }
    }
    final initResult = initialize(handle);
    if (initResult < 0) {
      throw StateError('初始化音频编码器失败 ($initResult)');
    }
    final args = calloc<Pointer<Utf8>>(4);
    Pointer<Utf8> commandString(String value) {
      final pointer = value.toNativeUtf8();
      return pointer;
    }

    args[0] = commandString('loadfile');
    args[1] = commandString(request.inputPath);
    args[2] = commandString('replace');
    args[3] = nullptr;
    try {
      final commandResult = command(handle, args);
      if (commandResult < 0) {
        throw StateError('启动音频转换失败 ($commandResult)');
      }
      final stopwatch = Stopwatch()..start();
      var finished = false;
      while (stopwatch.elapsed < const Duration(minutes: 20)) {
        final event = waitEvent(handle, 0.1);
        if (event == nullptr) continue;
        if (event.ref.eventId == 7) {
          if (event.ref.error != 0) {
            throw StateError('音频转换失败 (${event.ref.error})');
          }
          finished = true;
          break;
        }
      }
      if (!finished) {
        throw StateError('音频转换超时');
      }
    } finally {
      for (var i = 0; i < 3; i++) {
        if (args[i] != nullptr) calloc.free(args[i]);
      }
      calloc.free(args);
    }
    final converted = File(request.outputPath);
    if (!await converted.exists() || await converted.length() == 0) {
      throw StateError('转换后的音频文件为空');
    }
  } finally {
    for (final pointer in allocatedStrings) {
      calloc.free(pointer);
    }
    destroy(handle);
  }
}
