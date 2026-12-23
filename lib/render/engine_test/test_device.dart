import 'package:flutter/services.dart';

/// What does not change during a run.
class DeviceInfo {
  const DeviceInfo({
    required this.model,
    required this.system,
    required this.chip,
    required this.memoryMb,
    required this.gpu,
    required this.backend,
    required this.refreshRates,
    required this.isEmulator,
  });

  static const unknown = DeviceInfo(
    model: 'unknown',
    system: 'unknown',
    chip: 'unknown',
    memoryMb: 0,
    gpu: 'unknown',
    backend: 'unknown',
    refreshRates: [],
    isEmulator: false,
  );

  final String model;
  final String system;
  final String chip;
  final int memoryMb;
  final String gpu;

  /// The graphics system Flutter chose, from its own start-up message.
  final String backend;

  /// Every rate the display offers.
  final List<double> refreshRates;
  final bool isEmulator;
}

/// Whether these facts, as Android's `Build` class gives them, belong to an
/// emulator or a virtual machine. It must never be true for a real phone, so
/// it only knows names that no phone has.
bool looksLikeEmulator({
  required String hardware,
  required String product,
  required String fingerprint,
  required String model,
  required String abi,
  required String gpu,
}) {
  final board = hardware.toLowerCase();
  final name = product.toLowerCase();
  final driver = gpu.toLowerCase();
  // No phone with Android 10 or newer has an Intel or AMD processor.
  return abi.startsWith('x86') ||
      const ['ranchu', 'goldfish', 'cutf_cvm', 'ttvm_x86'].contains(board) ||
      board.startsWith('vbox') ||
      name.startsWith('sdk_') ||
      name.startsWith('google_sdk') ||
      name.startsWith('aosp_cf_') ||
      name.startsWith('vbox') ||
      name.contains('emulator') ||
      fingerprint.startsWith('generic') ||
      model.startsWith('Android SDK built for') ||
      const [
        'android emulator',
        'swiftshader',
        'llvmpipe',
        'softpipe',
        'virgl',
        'virtualbox',
        'vmware',
      ].any(driver.contains);
}

/// What can change while the phone gets warm.
class DeviceStatus {
  const DeviceStatus({
    required this.refreshRate,
    required this.heat,
    required this.batteryCelsius,
    required this.batteryPercent,
    required this.charging,
    required this.batterySaver,
    required this.displayWidth,
    required this.displayHeight,
    required this.sharesScreen,
  });

  final double refreshRate;

  /// Android's own scale, from "none" to "shutdown".
  final String heat;
  final double batteryCelsius;
  final int batteryPercent;
  final bool charging;
  final bool batterySaver;

  /// The whole display in pixels, system bars and cut-outs included.
  final int displayWidth;
  final int displayHeight;

  /// Split screen, or a window of its own.
  final bool sharesScreen;
}

/// Total memory as Android counts it, in MB.
typedef MemoryTotals = ({int total, int graphics});

/// The phone itself. Tests replace it.
abstract interface class TestDevice {
  Future<DeviceInfo> describe();

  Future<DeviceStatus> status();

  /// Slow, so call it only while nothing is measured.
  Future<MemoryTotals> memory();

  Future<void> keepScreenOn({required bool on});

  Future<void> share(String text);
}

/// Talks to `EngineTestChannel.kt`.
class AndroidTestDevice implements TestDevice {
  static const _channel = MethodChannel('smashwell/engine_test');

  Future<Map<String, Object?>> _map(String method) async =>
      (await _channel.invokeMapMethod<String, Object?>(method))!;

  @override
  Future<DeviceInfo> describe() async {
    final map = await _map('describe');
    return DeviceInfo(
      model: map['model']! as String,
      system: map['system']! as String,
      chip: map['chip']! as String,
      memoryMb: map['memoryMb']! as int,
      gpu: map['gpu']! as String,
      backend: map['backend']! as String,
      refreshRates: (map['refreshRates']! as List).cast<double>(),
      isEmulator: looksLikeEmulator(
        hardware: map['hardware']! as String,
        product: map['product']! as String,
        fingerprint: map['fingerprint']! as String,
        model: map['modelName']! as String,
        abi: map['abi']! as String,
        gpu: map['gpu']! as String,
      ),
    );
  }

  @override
  Future<DeviceStatus> status() async {
    final map = await _map('status');
    return DeviceStatus(
      refreshRate: map['refreshRate']! as double,
      heat: map['heat']! as String,
      batteryCelsius: map['batteryCelsius']! as double,
      batteryPercent: map['batteryPercent']! as int,
      charging: map['charging']! as bool,
      batterySaver: map['batterySaver']! as bool,
      displayWidth: map['displayWidth']! as int,
      displayHeight: map['displayHeight']! as int,
      sharesScreen: map['sharesScreen']! as bool,
    );
  }

  @override
  Future<MemoryTotals> memory() async {
    final map = await _map('memory');
    return (total: map['totalMb']! as int, graphics: map['graphicsMb']! as int);
  }

  @override
  Future<void> keepScreenOn({required bool on}) =>
      _channel.invokeMethod('keepScreenOn', on);

  @override
  Future<void> share(String text) => _channel.invokeMethod('share', text);
}
