import 'package:flutter/widgets.dart';
import 'package:smashwell/app/audio/feedback_service.dart';

/// Gives the controls below it what plays their sounds. Each kind of control
/// asks for it in one place, so a screen does not think of sounds.
///
/// The controls of a run do not use it: nothing in play sounds like a menu.
class MenuSounds extends InheritedWidget {
  const MenuSounds({required this.play, required super.child, super.key});

  /// Plays only while [works]. A screen that was left stays until the next
  /// frame, and a second press on it does nothing, so it must be silent.
  MenuSounds.onlyIf(
    bool Function() works, {
    required BuildContext context,
    required super.child,
    super.key,
  }) : play = _onlyIf(works, of(context));

  final void Function(MenuSound sound) play;

  static void Function(MenuSound) _onlyIf(
    bool Function() works,
    void Function(MenuSound) play,
  ) => (sound) {
    if (works()) play(sound);
  };

  /// Silent if there is none above, as in a test of one screen.
  static void Function(MenuSound) of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MenuSounds>()?.play ?? (_) {};

  /// [action] with the sound of a tap before it, because starting a run takes
  /// a while. Null, for a control that is off, stays null.
  static VoidCallback? tap(BuildContext context, VoidCallback? action) =>
      action == null
      ? null
      : () {
          of(context)(MenuSound.tap);
          action();
        };

  /// [action] with the sound of a tap after it. So the Sound switch is heard
  /// when it goes on, and not when it goes off.
  static VoidCallback? change(BuildContext context, VoidCallback? action) =>
      action == null
      ? null
      : () {
          final play = of(context);
          action();
          play(MenuSound.tap);
        };

  @override
  bool updateShouldNotify(MenuSounds oldWidget) => false;
}
