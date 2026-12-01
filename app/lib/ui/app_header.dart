import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../logic/auth_cubit.dart';
import 'l10n.dart';
import 'logo.dart';
import 'settings_screen.dart';
import 'user_avatar.dart';

/// The header every tab shares: the logo, the page title, the page's own
/// buttons, and the account button that opens settings.
class DahabyHeader extends StatelessWidget implements PreferredSizeWidget {
  const DahabyHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AppBar(
      toolbarHeight: 64,
      titleSpacing: 16,
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          const DahabyLogo(size: 34),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.2,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [...actions, const AccountButton(), const SizedBox(width: 12)],
    );
  }
}

/// The round button with the user's initial. Opens settings.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.select((AuthCubit? c) => c?.state.user);
    if (user == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: Semantics(
        button: true,
        label: context.t('الإعدادات والحساب', 'Settings and account'),
        child: GestureDetector(
          key: const Key('account-button'),
          onTap: () {
            HapticFeedback.selectionClick();
            openSettings(context);
          },
          child: UserAvatar(user: user, size: 38, ring: true),
        ),
      ),
    );
  }
}

String initialOf(String name) =>
    name.trim().isEmpty ? '؟' : name.trim().characters.first.toUpperCase();
