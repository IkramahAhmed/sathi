import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'grouped_list.dart';

/// One row of a plain list that is built lazily, with a hairline above it unless it is
/// the first row.
class CardSlice extends StatelessWidget {
  const CardSlice({required this.index, required this.child, this.inset = Space.xl, super.key});

  final int index;
  final Widget child;

  /// Space left and right. Use 0 inside a page that already has side padding.
  final double inset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: inset),
    child: PlainTiles(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (index > 0) const Divider(height: 1),
          child,
        ],
      ),
    ),
  );
}
