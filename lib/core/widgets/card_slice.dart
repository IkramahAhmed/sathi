import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// One row of an iOS grouped list that is built lazily: part of a rounded card,
/// with a hairline above it unless it is the first row. Stack [count] of these to
/// make one card.
class CardSlice extends StatelessWidget {
  const CardSlice({
    required this.index,
    required this.count,
    required this.child,
    this.dividerIndent = 56,
    this.inset = Space.l,
    super.key,
  });

  final int index;
  final int count;
  final Widget child;

  /// Space left and right of the card. Use 0 inside a page that already has side padding.
  final double inset;

  /// How far the hairline starts from the left, to line up with the row's text.
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    const radius = Radius.circular(Radii.card);
    final t = AppTokens.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Material(
        color: t.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(
            top: index == 0 ? radius : Radius.zero,
            bottom: index == count - 1 ? radius : Radius.zero,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (index > 0) Divider(height: 0.5, indent: dividerIndent, color: t.separator),
            child,
          ],
        ),
      ),
    );
  }
}
