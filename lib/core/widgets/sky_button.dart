import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Paints a filled button with the sky of its own screen.
Widget skyButtonBackground(BuildContext context, Set<WidgetState> states, Widget? child) {
  final body = child ?? const SizedBox.shrink();
  if (states.contains(WidgetState.disabled)) return body;
  return DecoratedBox(
    decoration: ShapeDecoration(gradient: AppTokens.of(context).button, shape: const StadiumBorder()),
    child: body,
  );
}

/// For a filled button that has its own colour, such as a red Delete.
Widget plainButtonBackground(BuildContext context, Set<WidgetState> states, Widget? child) =>
    child ?? const SizedBox.shrink();

/// The second kind of button: a light touch of the sky with coloured text.
ButtonStyle quietButton(BuildContext context) {
  final t = AppTokens.of(context);
  return FilledButton.styleFrom(
    backgroundColor: t.fill,
    foregroundColor: t.accent,
    disabledBackgroundColor: t.fill,
    disabledForegroundColor: t.tertiaryLabel,
    minimumSize: const Size(48, 46),
    padding: const EdgeInsets.symmetric(horizontal: 18),
    backgroundBuilder: plainButtonBackground,
  );
}

/// A floating button on the sky colours of its screen.
class SkyFab extends StatelessWidget {
  const SkyFab({required this.child, super.key});

  final FloatingActionButton child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      gradient: AppTokens.of(context).button,
      shape: const StadiumBorder(),
      shadows: const [BoxShadow(color: Color(0x330B1430), blurRadius: 18, offset: Offset(0, 6))],
    ),
    child: child,
  );
}

/// The round arrow at the end of a quick-add box.
class SkyRoundButton extends StatelessWidget {
  const SkyRoundButton({required this.icon, required this.onPressed, this.tooltip, super.key});

  final IconData icon;
  final String? tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(gradient: AppTokens.of(context).button, shape: BoxShape.circle),
    child: IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints.tightFor(width: 46, height: 46),
      color: Colors.white,
      icon: Icon(icon, size: 22),
      onPressed: onPressed,
    ),
  );
}
