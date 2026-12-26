import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/owner_hold.dart';
import 'package:smashwell/app/screens/press_gate.dart';
import 'package:smashwell/app/screens/screen_layout.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/app/screens/world_backdrop.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell/render/open_world/endless_world.dart';

/// The depth of the run as its result, how it compares with the best, and the
/// world where it ended. Android back goes to Home.
class GameOverScreen extends StatefulWidget {
  const GameOverScreen({
    required this.depth,
    required this.bestDepth,
    required this.newBest,
    required this.world,
    required this.endless,
    required this.onPlayAgain,
    required this.onHome,
    required this.onOpenSettings,
    required this.onShowReplayCounts,
    super.key,
  });

  /// A run often ends while the player is tapping fast, and such a tap is not
  /// a choice to play again. So nothing here reacts for [tapGuard], nor until
  /// [quietTime] after a finger last came down or lifted anywhere.
  static const tapGuard = Duration(milliseconds: 800);
  static const quietTime = Duration(milliseconds: 400);

  /// The score, in metres.
  final double depth;

  /// In metres. Not shown before the first whole metre.
  final double bestDepth;

  /// Whether this run is the deepest so far.
  final bool newBest;

  /// Where the run ended, from 1. 0 is Endless.
  final int world;

  /// Which room of Endless that was, for its name. Null in other worlds, or if
  /// nobody knows it. Then the name is that of [world].
  final EndlessRoom? endless;
  final VoidCallback onPlayAgain;
  final VoidCallback onHome;
  final VoidCallback onOpenSettings;

  /// A long hold on the title. Only the owner knows about it.
  final VoidCallback onShowReplayCounts;

  @override
  State<GameOverScreen> createState() => _GameOverScreenState();
}

class _GameOverScreenState extends State<GameOverScreen> {
  late final Timer _guard;
  Timer? _quietTimer;
  bool _guardOver = false;
  bool _quiet = true;

  @override
  void initState() {
    super.initState();
    _guard = Timer(
      GameOverScreen.tapGuard,
      () => setState(() => _guardOver = true),
    );
    // Sees every touch, even one that began before this screen was there.
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onTouch);
  }

  void _onTouch(PointerEvent event) {
    // Not moves: a finger resting on the edge is never quite still, and would
    // keep Play again closed.
    if (event is! PointerDownEvent &&
        event is! PointerUpEvent &&
        event is! PointerCancelEvent) {
      return;
    }
    _quietTimer?.cancel();
    _quietTimer = Timer(
      GameOverScreen.quietTime,
      () => setState(() => _quiet = true),
    );
    if (_quiet) setState(() => _quiet = false);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onTouch);
    _guard.cancel();
    _quietTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final best = wholeMetres(widget.bestDepth);
    final ready = _guardOver && _quiet;
    final look = LookScope.of(context);
    final worldName = switch (widget.endless) {
      (:final seed, :final room) => _endlessName(
        l10n,
        EndlessWorld.of(seed, room),
      ),
      null => l10n.worldName('w${widget.world}'),
    };
    // The name of an endless world says what colour its light has.
    final nameColor = widget.endless == null ? null : look.lightText;
    Widget quiet(String label, VoidCallback onPressed) => Expanded(
      child: PressGate(
        ready: ready,
        builder: ({required enabled}) => QuietButton(
          label: label,
          onPressed: enabled ? onPressed : null,
          height: 52,
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        // Too early, it was meant for the run.
        if (didPop || !_guardOver) return;
        MenuSounds.of(context)(MenuSound.back);
        widget.onHome();
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const WorldBackdrop(veil: WorldBackdrop.pageVeil),
            ScreenLayout(
              centred: true,
              top: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: math.min(MediaQuery.sizeOf(context).width - 32, 460),
                  child: DarkPanel(
                    line: widget.newBest ? look.secondLine : null,
                    glowing: widget.newBest,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 26),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PressGate(
                            ready: ready,
                            builder: ({required enabled}) => OwnerHold(
                              onHeld: enabled
                                  ? widget.onShowReplayCounts
                                  : null,
                              child: _OneLine(
                                TitleText(l10n.gameOver, size: 24),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _OneLine(
                            Text(
                              l10n.depthMetres(wholeMetres(widget.depth)),
                              style: boldText(context, 72),
                            ),
                          ),
                          if (widget.newBest || best > 0) ...[
                            const SizedBox(height: 6),
                            _OneLine(
                              widget.newBest
                                  ? TitleText(
                                      l10n.newBestDepth,
                                      size: 20,
                                      color: look.secondLine,
                                    )
                                  : Text(
                                      l10n.bestDepthIs(best),
                                      style: boldText(
                                        context,
                                        20,
                                        color: look.number,
                                      ),
                                    ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          _OneLine(
                            widget.newBest
                                ? GlowingText(
                                    worldName,
                                    size: 22,
                                    color: nameColor ?? look.secondLine,
                                  )
                                : Text(
                                    worldName,
                                    style: boldText(
                                      context,
                                      22,
                                      color: nameColor,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              main: PressGate(
                ready: ready,
                builder: ({required enabled}) => MainButton(
                  label: l10n.playAgain,
                  onPressed: enabled ? widget.onPlayAgain : null,
                  fontSize: 28,
                ),
              ),
              below: Row(
                children: [
                  quiet(l10n.home, widget.onHome),
                  const SizedBox(width: 12),
                  quiet(l10n.settings, widget.onOpenSettings),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _endlessName(AppLocalizations l10n, EndlessWorld world) =>
    l10n.endlessWorldName(world.lightName, 'w${world.kits.kit}');

/// Smaller if it is too long for one line, such as a very deep run.
class _OneLine extends StatelessWidget {
  const _OneLine(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: child);
}
