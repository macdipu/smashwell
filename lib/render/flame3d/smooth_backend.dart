// flame_3d 0.3.2 has no setting for multisampling, and its public classes hide
// the textures that a pass draws into. This file reaches into that one pinned
// version. After an upgrade, read it again: smooth_edges_test.dart fails if the
// fields used here are gone.
// ignore_for_file: implementation_imports
import 'dart:ui' show Color;

import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/src/graphics/backend/flutter_gpu/gpu_backend.dart'
    as flame;
import 'package:flutter/foundation.dart';
// Part of the Flutter SDK, and a dependency of flame_3d.
// ignore: depend_on_referenced_packages
import 'package:flutter_gpu/gpu.dart' as gpu;

/// flame_3d's own backend, with smooth edges: every pixel that an edge crosses
/// is worked out from 4 places instead of 1. The colour of a surface is still
/// worked out once for each pixel.
///
/// The 4 values of a pixel are joined at the end of the pass, by the GPU. They
/// never leave its tile memory, if it has that.
base class SmoothBackend extends flame.GpuBackend {
  SmoothBackend._(this.loaded);

  /// The one switch. Off with `--dart-define=SMOOTH_EDGES=false`. A change
  /// counts for pictures of a new size.
  static bool enabled = const bool.fromEnvironment(
    'SMOOTH_EDGES',
    defaultValue: true,
  );

  /// Whether this device can do it. Some phones with OpenGL ES cannot, and draw
  /// as before.
  static bool get supported => askSupport();

  /// These two ask the GPU. Tests replace them, to be a device that cannot.
  @visibleForTesting
  static bool Function() askSupport = () =>
      gpu.gpuContext.doesSupportOffscreenMSAA;

  @visibleForTesting
  static gpu.Texture Function(gpu.Texture like) makeSamples = (like) =>
      gpu.gpuContext.createTexture(
        gpu.StorageMode.deviceTransient,
        like.width,
        like.height,
        format: like.format,
        sampleCount: 4,
        enableShaderReadUsage: false,
      );

  /// The backend that has read the shaders.
  @visibleForTesting
  final GpuBackend loaded;

  /// Loads flame_3d's backend and puts this one in its place.
  static Future<void> initialize() async {
    await GpuBackend.initialize();
    SmoothBackend._(GpuBackend.instance);
  }

  @override
  GpuShaderLibrary loadShaderLibrary(String assetName) =>
      loaded.loadShaderLibrary(assetName);

  @override
  GpuRenderTarget createRenderTarget({
    required int width,
    required int height,
    required Color clearValue,
  }) {
    final target = super.createRenderTarget(
      width: width,
      height: height,
      clearValue: clearValue,
    );
    if (!enabled || !supported) return target;
    try {
      _smooth(target);
    } on Object catch (error, stack) {
      // Jagged edges are better than no picture.
      enabled = false;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'smashwell render',
          context: ErrorDescription('while turning on smooth edges'),
        ),
      );
    }
    return target;
  }

  /// Lets [target] draw into textures with 4 samples, and its own texture take
  /// the result.
  void _smooth(GpuRenderTarget target) {
    // The class is private, but its field is not.
    final raw = (target as dynamic).raw as gpu.RenderTarget;
    final color = raw.colorAttachments.single;
    final depth = raw.depthStencilAttachment!;
    // Both are made before anything is changed.
    final (colors, depths) = (
      makeSamples(color.texture),
      makeSamples(depth.texture),
    );
    color
      ..resolveTexture = color.texture
      ..texture = colors
      ..storeAction = gpu.StoreAction.multisampleResolve;
    depth.texture = depths;
  }
}
