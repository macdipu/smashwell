import 'package:flutter/semantics.dart' show TapSemanticEvent;
import 'package:flutter/widgets.dart';
import 'package:smashwell/app/audio/feedback_service.dart';

/// Gives the controls below it what plays their sounds. Each kind of control
/// asks for it in one place, so a screen does not think of sounds.
///
/// The controls turn off Flutter's own feedback, because it plays Android's
/// click. It would also tell TalkBack of the press, so that is done here.
class MenuSounds extends InheritedWidget {
  const MenuSounds({required this._play, required super.child, super.key})
    : _works = _always;

  /// For controls that do something only while [works]. A screen that was left
  /// stays until the next frame, and a second press on it must be silent.
  MenuSounds.onlyIf(
    bool Function() works, {
    required BuildContext context,
    required super.child,
    super.key,
  }) : _play = _above(context)?._play ?? _silence,
       _works = _both(works, _above(context)?._works ?? _always);

  final void Function(MenuSound sound) _play;
  final bool Function() _works;

  static bool _always() => true;
  static void _silence(MenuSound sound) {}
  static bool Function() _both(bool Function() a, bool Function() b) =>
      () => a() && b();

  static MenuSounds? _above(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MenuSounds>();

  /// Silent if there is none above, as in a test of one screen.
  static void Function(MenuSound) of(BuildContext context) {
    final sounds = _above(context);
    return (sound) {
      if (sounds != null && sounds._works()) sounds._play(sound);
    };
  }

  /// [action] with the sound of a tap before it, because starting a run takes
  /// a while. Null, for a control that is off, stays null.
  ///
  /// [context] must be right above the control, here and below, or TalkBack is
  /// told of the wrong one.
  static VoidCallback? tap(BuildContext context, VoidCallback? action) =>
      action == null
      ? null
      : () {
          _tellTalkBack(context);
          of(context)(MenuSound.tap);
          action();
        };

  /// [action] with the sound of a tap after it. So the Sound switch is heard
  /// when it goes on, and not when it goes off.
  static VoidCallback? change(BuildContext context, VoidCallback? action) =>
      action == null
      ? null
      : () {
          _tellTalkBack(context);
          final play = of(context);
          action();
          play(MenuSound.tap);
        };

  /// [action] without a sound of its own: those of a run have none, and the
  /// page that an arrow closes has it.
  static VoidCallback? silent(BuildContext context, VoidCallback? action) =>
      action == null
      ? null
      : () {
          _tellTalkBack(context);
          action();
        };

  static void _tellTalkBack(BuildContext context) {
    if (!(_above(context)?._works() ?? true)) return;
    context.findRenderObject()?.sendSemanticsEvent(const TapSemanticEvent());
  }

  @override
  bool updateShouldNotify(MenuSounds oldWidget) => false;
}
