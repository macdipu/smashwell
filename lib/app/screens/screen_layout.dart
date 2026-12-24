import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The layout of a screen around its main button, which is in reach of a
/// thumb: [top] above it, and [below] under it.
class ScreenLayout extends StatelessWidget {
  const ScreenLayout({
    required this.top,
    required this.main,
    this.below,
    this.centred = false,
    super.key,
  });

  /// Has to get smaller by itself if there is little room.
  final Widget top;
  final Widget main;
  final Widget? below;

  /// Whether [top] is in the middle of its room, and not at its upper edge.
  final bool centred;

  @override
  Widget build(BuildContext context) {
    final cut = MediaQuery.paddingOf(context);
    final below = this.below;
    return CustomMultiChildLayout(
      delegate: _Delegate(
        safe: EdgeInsets.fromLTRB(
          math.max(cut.left, 16),
          math.max(cut.top, 8),
          math.max(cut.right, 16),
          math.max(cut.bottom, 16),
        ),
        centred: centred,
      ),
      children: [
        LayoutId(id: _Part.top, child: top),
        LayoutId(id: _Part.main, child: main),
        if (below != null) LayoutId(id: _Part.below, child: below),
      ],
    );
  }
}

enum _Part { top, main, below }

class _Delegate extends MultiChildLayoutDelegate {
  _Delegate({required this.safe, required this.centred});

  final EdgeInsets safe;
  final bool centred;

  /// Where the middle of the main button is, as a share of the height, if
  /// there is room below it.
  static const _mainAt = 0.77;
  static const _gap = 14.0;
  static const _widest = 460.0;

  @override
  void performLayout(Size size) {
    final area = safe.deflateRect(Offset.zero & size);
    final loose = BoxConstraints(
      maxWidth: math.min(area.width, _widest),
      maxHeight: math.max(0, area.height),
    );
    void place(_Part part, Size child, double top) =>
        positionChild(part, Offset(area.center.dx - child.width / 2, top));

    var bottom = area.bottom;
    if (hasChild(_Part.below)) {
      final below = layoutChild(_Part.below, loose);
      final main = layoutChild(_Part.main, loose);
      final top = math.min(
        size.height * _mainAt - main.height / 2,
        area.bottom - below.height - _gap - main.height,
      );
      place(_Part.main, main, top);
      place(_Part.below, below, top + main.height + _gap);
      bottom = top;
    } else {
      final main = layoutChild(_Part.main, loose);
      final top = math.min(
        size.height * _mainAt - main.height / 2,
        area.bottom - main.height,
      );
      place(_Part.main, main, top);
      bottom = top;
    }

    // The name begins at 8% of the height in the pictures of Home.
    final begin = centred ? area.top : math.max(area.top, size.height * 0.08);
    final room = math.max<double>(0, bottom - _gap - begin);
    final top = layoutChild(_Part.top, loose.copyWith(maxHeight: room));
    place(_Part.top, top, begin + (centred ? (room - top.height) / 2 : 0));
  }

  @override
  bool shouldRelayout(_Delegate oldDelegate) =>
      oldDelegate.safe != safe || oldDelegate.centred != centred;
}
