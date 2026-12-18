import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// U-72 — the swap icon (⇄) on the avatar's TOP-START corner, centred on the
/// circle's 45° point so it reads as a badge of the avatar (owner's preview,
/// 05/12/2026: moved there from the end side and made a little smaller).
/// The corners of the CELL belong to the selection check and the agenda mark,
/// the bottom line to the handoff time or the frozen mark; the avatar's own
/// corner collides with none of them, and the icon survives the today and
/// selected rings that cover the dashed border.
///
/// The avatar keeps its own size: the badge overflows the avatar's box
/// sideways and, at most by [maxLift] (the calendar passes
/// `DayCellType.gap`), upwards — no layout change, so the U-28/U-39 height
/// budget is untouched and the day number above is never touched.
///
/// Shared since the owner's QA of 18/12/2026: the Hoje card wears the SAME
/// mark on the responsible's avatar, in place of a "Trocado" pill that
/// pushed the band to four lines. The disc's colours and its thin ring are the tokens'
/// ([AppTokens.swapBadge]): they differ by theme, by the owner's preview.
class SwapBadged extends StatelessWidget {
  final bool swapped;
  final double avatarRadius;
  final SwapBadgeColors colors;
  final Key badgeKey;
  final Widget child;

  /// How far above the avatar's box the disc may reach; null = no clamp.
  final double? maxLift;

  const SwapBadged({
    super.key,
    required this.swapped,
    required this.avatarRadius,
    required this.colors,
    required this.badgeKey,
    required this.child,
    this.maxLift,
  });

  /// The disc's diameter for an avatar of [radius]: about 8.5 dp on the
  /// compact 18 dp avatar, 11.4 dp on the comfortable 24 dp one. A mark, not
  /// text — fixed dp, never scaled with the reader's font.
  static double diameterFor(double radius) => radius * 0.95;

  /// The circle's 45° point, measured from the avatar box's corner.
  static double _cornerInset(double radius) => radius * (1 - math.sqrt1_2);

  @override
  Widget build(BuildContext context) {
    if (!swapped) return child;
    final d = diameterFor(avatarRadius);
    final side = avatarRadius * 2;
    return SizedBox(
      width: side,
      height: side,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: child),
          PositionedDirectional(
            // Centred on the top-start 45° point of the circle; never higher
            // than the gap under the day number.
            start: _cornerInset(avatarRadius) - d / 2,
            top: maxLift == null
                ? _cornerInset(avatarRadius) - d / 2
                : math.max(_cornerInset(avatarRadius) - d / 2, -maxLift!),
            child: Container(
              key: badgeKey,
              width: d,
              height: d,
              decoration: BoxDecoration(
                color: colors.fill,
                shape: BoxShape.circle,
                border: Border.all(
                    color: colors.ring, width: AppTokens.swapBadgeRing),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.swap_horiz, size: d * 0.9, color: colors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
