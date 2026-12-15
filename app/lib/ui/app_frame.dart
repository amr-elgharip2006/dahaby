import 'package:flutter/material.dart';

import 'assistant_avatar.dart';

import 'l10n.dart';
import 'logo.dart';
import 'theme.dart';

/// On a wide screen (the web build on a computer), shows the app at phone
/// size in the middle of the page instead of stretching it like a website.
/// On a phone it is the app as is.
class AppFrame extends StatelessWidget {
  const AppFrame({super.key, required this.child});

  final Widget child;

  static const phoneWidth = 430.0;
  static const maxPhoneHeight = 920.0;

  /// Below this width the app fills the screen.
  static const wideFrom = 640.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width < wideFrom) return child;

    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final height = (media.size.height - 48).clamp(560.0, maxPhoneHeight);
    final phone = Size(phoneWidth, height);
    final side = media.size.width >= 1100;

    return ColoredBox(
      color: scheme.surface,
      child: Stack(
        children: [
          // Two soft gold lights behind the phone.
          Positioned(
            top: -160,
            right: -120,
            child: _Glow(
              color: Brand.gold.withValues(alpha: dark ? 0.18 : 0.22),
            ),
          ),
          Positioned(
            bottom: -200,
            left: -140,
            child: _Glow(
              color: const Color(
                0xFF8B5CF6,
              ).withValues(alpha: dark ? 0.14 : 0.10),
            ),
          ),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (side) ...[const _Pitch(), const SizedBox(width: 72)],
                _PhoneShell(size: phone, dark: dark, child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The phone-sized box with a rounded border and a shadow. The app inside
/// sees the box's size as its screen.
class _PhoneShell extends StatelessWidget {
  const _PhoneShell({
    super.key,
    required this.size,
    required this.dark,
    required this.child,
  });

  final Size size;
  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Container(
      width: size.width,
      height: size.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(40),
        border: Border.all(
          color: dark ? const Color(0xFF2A2E37) : Colors.white,
          width: 6,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.5 : 0.16),
            blurRadius: 60,
            offset: const Offset(0, 24),
          ),
        ],
      ),
      child: MediaQuery(
        data: media.copyWith(
          size: Size(size.width - 12, size.height - 12),
          padding: EdgeInsets.zero,
          viewPadding: EdgeInsets.zero,
        ),
        child: child,
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: 520,
      height: 520,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    ),
  );
}

/// The words beside the phone on a big screen.
class _Pitch extends StatelessWidget {
  const _Pitch({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DahabyLogo(size: 72),
          const SizedBox(height: 22),
          Text(
            context.t('دهبي', 'Dahaby'),
            style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            context.t(
              'أسعار الدهب والفضة والعملات بالجنيه المصري، لحظة بلحظة. ومعاك ليلى، مساعدة ذكية تشرحلك السوق وتتابع محفظتك.',
              'Gold, silver and currency prices in Egyptian pounds, live. With Layla, a smart assistant who explains the market and follows your portfolio.',
            ),
            style: text.titleMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 20),
          const _PitchPoints(),
          const SizedBox(height: 18),
          const _LaylaCard(),
        ],
      ),
    );
  }
}

/// Three short lines, each with an icon, on what the app does.
class _PitchPoints extends StatelessWidget {
  const _PitchPoints({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (icon, line) in [
          (
            Icons.show_chart_rounded,
            context.t(
              'أسعار مباشرة وتاريخ السوق من 2016',
              'Live prices and market history since 2016',
            ),
          ),
          (
            Icons.account_balance_wallet_outlined,
            context.t(
              'محفظة متزامنة على كل أجهزتك',
              'A portfolio synced on all your devices',
            ),
          ),
          (
            Icons.auto_awesome_outlined,
            context.t(
              'ليلى بتشرح الأرقام من غير نصايح',
              'Layla explains numbers, no advice',
            ),
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Icon(icon, color: scheme.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(child: Text(line, style: text.bodyLarge)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Layla's face and a line about her.
class _LaylaCard extends StatelessWidget {
  const _LaylaCard({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          const AssistantMascot(size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('ليلى', 'Layla'),
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  context.t(
                    'مساعدتك الذكية. اسألها عن أي سعر أو عن محفظتك.',
                    'Your smart assistant. Ask her about any price or your portfolio.',
                  ),
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
