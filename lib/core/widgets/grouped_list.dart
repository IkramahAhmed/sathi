import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';

/// Plain rows with a hairline between them. No box: the text lines up with the page.
class GroupedSection extends StatelessWidget {
  const GroupedSection({required this.children, this.inset = 0, super.key});

  final List<Widget> children;

  /// Space left and right, for pages that have no side padding.
  final double inset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: inset),
    child: PlainTiles(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(height: 1),
            child,
          ],
        ],
      ),
    ),
  );
}

/// Lets list tiles start exactly where the page's text starts.
class PlainTiles extends StatelessWidget {
  const PlainTiles({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      // Tiles paint their press highlight on the nearest Material.
      Material(
        type: MaterialType.transparency,
        child: ListTileTheme.merge(contentPadding: EdgeInsets.zero, child: child),
      );
}

/// The name of a part of a page, with an optional button at the end.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.label, {this.trailing, this.onTap, super.key});

  final String label;

  /// Opens the same page as the button at the end, for people who tap the title.
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

/// One row of text: a title, a quiet line under it and something at the end.
class PlainRow extends StatelessWidget {
  const PlainRow({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.subtitleColor,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final Color? subtitleColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: Space.s)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(color: titleColor),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: subtitleColor ?? t.secondaryLabel),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: Space.m), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A plain row that opens another page.
class GroupedRow extends StatelessWidget {
  const GroupedRow({required this.label, required this.onTap, this.subtitle, super.key});

  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PlainRow(
    title: label,
    subtitle: subtitle,
    onTap: onTap,
    trailing: Icon(CupertinoIcons.chevron_forward, size: 16, color: AppTokens.of(context).tertiaryLabel),
  );
}

/// A round checkbox whose circle lines up with the text above and below it. The box
/// around the circle hangs over the edge, so it is still easy to tap.
class EdgeCheckbox extends StatelessWidget {
  const EdgeCheckbox({required this.value, required this.onChanged, super.key});

  final bool value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 34,
    height: 48,
    child: OverflowBox(
      minWidth: 48,
      maxWidth: 48,
      alignment: AlignmentDirectional.centerEnd,
      child: Checkbox(value: value, onChanged: onChanged),
    ),
  );
}
