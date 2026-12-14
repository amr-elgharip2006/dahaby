import 'package:go_router/go_router.dart';
import '../router.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../logic/assistant_cubit.dart';
import '../logic/auth_cubit.dart';
import '../logic/settings_cubit.dart';
import 'l10n.dart';
import 'theme.dart';
import 'user_avatar.dart';

/// Opens settings as a page that slides in, like any app.
void openSettings(BuildContext context) {
  context.push(AppRoutes.settings);
}

/// The account, the look, the language and signing out.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.select((AuthCubit c) => c.state.user);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final mode = context.watch<SettingsCubit>().state;
    final lang = context.watch<LocaleCubit>().state.languageCode;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('الإعدادات', 'Settings')),
        centerTitle: true,
      ),
      body: user == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                // Profile.
                Center(
                  child: GestureDetector(
                    key: const Key('change-avatar'),
                    onTap: () => _pickAvatar(context),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        UserAvatar(user: user, size: 96, ring: true),
                        PositionedDirectional(
                          bottom: 2,
                          end: 2,
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: scheme.onSurface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: scheme.surface,
                                width: 2.5,
                              ),
                            ),
                            child: Icon(
                              LucideIcons.camera,
                              size: 15,
                              color: scheme.surface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        user.name,
                        style: text.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (user.isAdmin) ...[
                      const SizedBox(width: 8),
                      _Tag(context.t('أدمن', 'Admin')),
                    ],
                  ],
                ),
                Text(
                  user.email,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 22),

                _Group(
                  title: context.t('الحساب', 'Account'),
                  children: [
                    _Row(
                      icon: LucideIcons.userPen,
                      color: const Color(0xFF3B82F6),
                      label: context.t('تعديل الاسم', 'Edit name'),
                      onTap: () => _rename(context, user.name),
                    ),
                    _Row(
                      icon: LucideIcons.smile,
                      color: const Color(0xFFF59E0B),
                      label: context.t('الصورة', 'Picture'),
                      onTap: () => _pickAvatar(context),
                    ),
                    _Row(
                      icon: LucideIcons.keyRound,
                      color: const Color(0xFF10B981),
                      label: context.t('تغيير الباسورد', 'Change password'),
                      onTap: () => _changePassword(context),
                    ),
                    _Row(
                      icon: LucideIcons.cloudCheck,
                      color: const Color(0xFF8B5CF6),
                      label: context.t('المحفظة متزامنة', 'Portfolio synced'),
                      trailing: Text(
                        context.t('على كل أجهزتك', 'on all devices'),
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),

                _Group(
                  title: context.t('المظهر', 'Appearance'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: CupertinoSlidingSegmentedControl<ThemeMode>(
                        groupValue: mode,
                        thumbColor: scheme.surfaceContainerLowest,
                        backgroundColor: scheme.surfaceContainerHigh,
                        onValueChanged: (m) {
                          if (m == null) return;
                          HapticFeedback.selectionClick();
                          context.read<SettingsCubit>().setMode(m);
                        },
                        children: {
                          ThemeMode.light: _Seg(
                            LucideIcons.sun,
                            context.t('فاتح', 'Light'),
                          ),
                          ThemeMode.dark: _Seg(
                            LucideIcons.moon,
                            context.t('غامق', 'Dark'),
                          ),
                          ThemeMode.system: _Seg(
                            LucideIcons.smartphone,
                            context.t('تلقائي', 'Auto'),
                          ),
                        },
                      ),
                    ),
                  ],
                ),

                _Group(
                  title: context.t('اللغة', 'Language'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: CupertinoSlidingSegmentedControl<String>(
                        key: const Key('language'),
                        groupValue: lang,
                        thumbColor: scheme.surfaceContainerLowest,
                        backgroundColor: scheme.surfaceContainerHigh,
                        onValueChanged: (l) {
                          if (l == null) return;
                          HapticFeedback.selectionClick();
                          context.read<LocaleCubit>().set(l);
                        },
                        children: const {
                          'ar': _Seg(LucideIcons.languages, 'العربية'),
                          'en': _Seg(LucideIcons.globe, 'English'),
                        },
                      ),
                    ),
                  ],
                ),

                _Group(
                  title: context.t('ليلى (المساعدة)', 'Layla (assistant)'),
                  children: [
                    _Row(
                      icon: LucideIcons.messageSquareX,
                      color: const Color(0xFFEC4899),
                      label: context.t('مسح المحادثة', 'Clear the chat'),
                      onTap: () {
                        context.read<AssistantCubit>().clear();
                        _toast(
                          context,
                          context.t('اتمسحت المحادثة', 'Chat cleared'),
                        );
                      },
                    ),
                  ],
                ),

                _Group(
                  title: context.t('عن دهبي', 'About Dahaby'),
                  children: [
                    _Row(
                      icon: LucideIcons.database,
                      color: const Color(0xFF64748B),
                      label: context.t('مصادر الأسعار', 'Price sources'),
                      trailing: Text(
                        'Daleelak · gold-api · ER-API',
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    _Row(
                      icon: LucideIcons.info,
                      color: const Color(0xFF64748B),
                      label: context.t('الإصدار', 'Version'),
                      trailing: Text(
                        '1.0.0',
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 18),
                  child: Text(
                    context.t(
                      'ليلى بتشرح الأرقام وبس، مش نصيحة بيع أو شرا.',
                      'Layla explains the numbers. It is not buy or sell advice.',
                    ),
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),

                _Group(
                  children: [
                    _Row(
                      key: const Key('logout'),
                      icon: LucideIcons.logOut,
                      color: scheme.error,
                      label: context.t('تسجيل خروج', 'Sign out'),
                      danger: true,
                      chevron: false,
                      onTap: () => _logout(context),
                    ),
                  ],
                ),
                Center(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSurfaceVariant,
                    ),
                    onPressed: () => _confirmDelete(context),
                    child: Text(context.t('مسح الحساب', 'Delete account')),
                  ),
                ),
              ],
            ),
    );
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _logout(BuildContext context) async {
    final auth = context.read<AuthCubit>();
    final yes = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(context.t('تسجيل خروج؟', 'Sign out?')),
        message: Text(
          context.t(
            'محفظتك هتفضل محفوظة على حسابك.',
            'Your portfolio stays saved to your account.',
          ),
        ),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('خروج', 'Sign out')),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(context.t('إلغاء', 'Cancel')),
        ),
      ),
    );
    if (yes != true || !context.mounted) return;
    context.go(AppRoutes.home);
    await auth.logout();
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final auth = context.read<AuthCubit>();
    final yes = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(context.t('تمسح حسابك؟', 'Delete your account?')),
        content: Text(
          context.t(
            'هيتمسح حسابك ومحفظتك من السيرفر نهائياً، ومش هينفع ترجعهم.',
            'Your account and portfolio will be deleted for good.',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.t('لأ', 'No')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('امسح', 'Delete')),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    context.go(AppRoutes.home);
    await auth.deleteAccount();
  }

  Future<void> _rename(BuildContext context, String current) async {
    final controller = TextEditingController(text: current);
    final auth = context.read<AuthCubit>();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('اسمك', 'Your name')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(counterText: ''),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.t('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(context.t('حفظ', 'Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || name.trim() == current) return;
    final error = await auth.rename(name.trim());
    if (context.mounted) {
      _toast(context, error ?? context.t('اتغير الاسم', 'Name updated'));
    }
  }

  Future<void> _changePassword(BuildContext context) async {
    final auth = context.read<AuthCubit>();
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          BlocProvider.value(value: auth, child: const _PasswordSheet()),
    );
    if (done == true && context.mounted) {
      _toast(
        context,
        context.t(
          'اتغير الباسورد، وخرجنا من باقي الأجهزة',
          'Password changed. Other devices were signed out.',
        ),
      );
    }
  }

  Future<void> _pickAvatar(BuildContext context) async {
    final auth = context.read<AuthCubit>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          BlocProvider.value(value: auth, child: const _AvatarSheet()),
    );
  }
}

class _AvatarSheet extends StatefulWidget {
  const _AvatarSheet({super.key});

  @override
  State<_AvatarSheet> createState() => _AvatarSheetState();
}

class _AvatarSheetState extends State<_AvatarSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _run(
    Future<String?> Function() call, {
    bool close = true,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await call();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null && close) Navigator.pop(context);
  }

  Future<void> _fromDevice() async {
    final auth = context.read<AuthCubit>();
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 320,
      maxHeight: 320,
      imageQuality: 82,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    await _run(() => auth.setPhoto(bytes));
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select((AuthCubit c) => c.state.user);
    if (user == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final current = user.photo == null ? cartoonOf(user) : -1;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t('اختار صورتك', 'Pick your picture'),
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              context.t(
                'صورتك الحقيقية من الجهاز، أو وش 3D شبهك.',
                'Your real photo from your device, or a 3D face like you.',
              ),
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              key: const Key('gender'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'm',
                  label: Text(context.t('راجل', 'Man')),
                  icon: const Icon(LucideIcons.user),
                ),
                ButtonSegment(
                  value: 'f',
                  label: Text(context.t('ست', 'Woman')),
                  icon: const Icon(LucideIcons.userRound),
                ),
              ],
              emptySelectionAllowed: true,
              selected: {?user.gender},
              onSelectionChanged: _busy
                  ? null
                  : (v) {
                      if (v.isEmpty) return;
                      final auth = context.read<AuthCubit>();
                      _run(() => auth.setGender(v.first), close: false);
                    },
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 6,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final i in cartoonsFor(user.gender))
                  GestureDetector(
                    key: Key('cartoon-$i'),
                    onTap: _busy
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            final auth = context.read<AuthCubit>();
                            _run(() async {
                              if (user.photo != null) {
                                final e = await auth.removePhoto();
                                if (e != null) return e;
                              }
                              return auth.setAvatar('c$i');
                            });
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i == current ? Brand.gold : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: FittedBox(
                        child: CartoonAvatar(index: i, size: 64),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('photo-from-device'),
              onPressed: _busy ? null : _fromDevice,
              icon: const Icon(LucideIcons.image),
              label: Text(context.t('صورة من الجهاز', 'Photo from device')),
            ),
            if (user.photo != null)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(context.read<AuthCubit>().removePhoto),
                child: Text(context.t('شيل الصورة', 'Remove photo')),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Center(child: CupertinoActivityIndicator()),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet({super.key});

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_next.text.length < 8) {
      setState(
        () => _error = context.t(
          'الباسورد الجديد لازم يكون 8 حروف أو أكتر.',
          'The new password needs at least 8 characters.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await context.read<AuthCubit>().changePassword(
      _current.text,
      _next.text,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.t('تغيير الباسورد', 'Change password'),
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _current,
            obscureText: true,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: context.t('الباسورد الحالي', 'Current password'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _next,
            obscureText: true,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: context.t('الباسورد الجديد', 'New password'),
              helperText: context.t('8 حروف أو أكتر', '8 characters or more'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const CupertinoActivityIndicator()
                : Text(context.t('حفظ', 'Save')),
          ),
        ],
      ),
    );
  }
}

/// A titled, rounded group of rows, like iOS settings.
class _Group extends StatelessWidget {
  const _Group({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 14, bottom: 6),
              child: Text(
                title!,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Material(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 58,
                      color: scheme.outlineVariant,
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    this.onTap,
    this.trailing,
    this.danger = false,
    this.chevron = true,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15.5,
                  color: danger ? scheme.error : scheme.onSurface,
                ),
              ),
            ),
            ?trailing,
            if (onTap != null && chevron)
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? LucideIcons.chevronLeft
                    : LucideIcons.chevronRight,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

class _Seg extends StatelessWidget {
  const _Seg(this.icon, this.label, {super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}
