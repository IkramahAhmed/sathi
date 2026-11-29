import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';

/// An iOS "inset grouped" block: rows on one rounded card with hairlines between.
class GroupedSection extends StatelessWidget {
  const GroupedSection({required this.children, this.inset = 0, super.key});

  final List<Widget> children;

  /// Space left and right of the card, for pages that have no side padding.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      // Full width even when the parent column lets its children shrink.
      child: SizedBox(
        width: double.infinity,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 0.5, indent: 56, color: t.separator),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of a [GroupedSection]: a small tinted icon tile, a label and a chevron.
class GroupedRow extends StatelessWidget {
  const GroupedRow({
    required this.icon,
    required this.tint,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final Color tint;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.l,
            vertical: Space.s,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: tint,
                  shape: AppShape.rounded(7),
                ),
                child: SizedBox.square(
                  dimension: 30,
                  child: Icon(icon, size: 18, color: Colors.white),
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              Icon(
                CupertinoIcons.chevron_forward,
                size: 16,
                color: t.tertiaryLabel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
