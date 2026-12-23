import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/test_device.dart';

bool _check({
  String hardware = 'mt6765',
  String product = 'a03nnxx',
  String fingerprint = 'samsung/a03nnxx/a03:11/RP1A.200720.012/A035F:user',
  String model = 'SM-A035F',
  String abi = 'armeabi-v7a',
  String gpu = 'PowerVR Rogue GE8320, OpenGL ES 3.2',
}) => looksLikeEmulator(
  hardware: hardware,
  product: product,
  fingerprint: fingerprint,
  model: model,
  abi: abi,
  gpu: gpu,
);

void main() {
  test('real phones are not flagged', () {
    expect(_check(), isFalse);
    // Google's own phones, and a phone whose driver goes through ANGLE.
    expect(
      _check(
        hardware: 'oriole',
        product: 'oriole',
        fingerprint: 'google/oriole/oriole:15/AP4A.250105.002/1:user',
        model: 'Pixel 6',
        abi: 'arm64-v8a',
        gpu: 'ANGLE (ARM, Vulkan 1.3.247 (Mali-G78)), OpenGL ES 3.2',
      ),
      isFalse,
    );
    expect(
      _check(hardware: 'qcom', model: 'Redmi 9A', gpu: 'Adreno (TM) 610'),
      isFalse,
    );
    // Android One and Go phones.
    expect(
      _check(hardware: 'ums9230', product: 'TECNO_BG6', gpu: 'Mali-G57'),
      isFalse,
    );
  });

  test('each sign of an emulator is enough', () {
    expect(_check(hardware: 'ranchu'), isTrue);
    expect(_check(hardware: 'goldfish'), isTrue);
    expect(_check(hardware: 'cutf_cvm'), isTrue);
    expect(_check(hardware: 'vbox86'), isTrue);
    expect(_check(product: 'sdk_gphone64_arm64'), isTrue);
    expect(_check(product: 'google_sdk'), isTrue);
    expect(_check(product: 'aosp_cf_arm64_phone'), isTrue);
    expect(_check(product: 'vbox86p'), isTrue);
    expect(_check(product: 'emulator64_arm64'), isTrue);
    expect(_check(fingerprint: 'generic/sdk/generic:11/x:eng'), isTrue);
    expect(_check(model: 'Android SDK built for arm64'), isTrue);
    expect(_check(abi: 'x86_64'), isTrue);
    expect(_check(gpu: 'Android Emulator OpenGL ES Translator'), isTrue);
    expect(_check(gpu: 'Google SwiftShader, OpenGL ES 3.0'), isTrue);
  });
}
