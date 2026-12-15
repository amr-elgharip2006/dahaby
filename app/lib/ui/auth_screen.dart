import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../logic/auth_cubit.dart';
import '../logic/settings_cubit.dart';
import 'glass.dart';
import 'l10n.dart';
import 'logo.dart';
import 'theme.dart';
import 'user_avatar.dart';

/// Sign in or create an account. Always dark, gold light behind glass.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _register = false;
  bool _hidePassword = true;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  /// Sign-up only: 'm' or 'f' (picks a fitting 3D face) and an optional photo.
  String? _gender;
  Uint8List? _photo;

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 320,
      maxHeight: 320,
      imageQuality: 82,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (mounted) setState(() => _photo = bytes);
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthCubit>();
    if (_register) {
      auth.register(
        _name.text.trim(),
        _email.text.trim(),
        _password.text,
        gender: _gender,
        photo: _photo,
      );
    } else {
      auth.login(_email.text.trim(), _password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: dahabyTheme(Brightness.dark),
      child: _AuthLayout(
        card: Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ModeSwitch(
                  register: _register,
                  onChanged: (v) {
                    context.read<AuthCubit>().clearError();
                    setState(() => _register = v);
                  },
                ),
                const SizedBox(height: 18),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  child: _register
                      ? _SignUpExtras(
                          gender: _gender,
                          photo: _photo,
                          name: _name,
                          onGender: (g) => setState(() => _gender = g),
                          onPhoto: _pickPhoto,
                        )
                      : const SizedBox(width: double.infinity),
                ),
                _EmailField(controller: _email),
                const SizedBox(height: 12),
                _PasswordField(
                  controller: _password,
                  hidden: _hidePassword,
                  register: _register,
                  onToggleHidden: () =>
                      setState(() => _hidePassword = !_hidePassword),
                  onSubmitted: _submit,
                ),
                _SubmitArea(register: _register, onSubmit: _submit),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The dark page around the form: the glowing backdrop, the language button,
/// the name of the app on top and a note under the form.
class _AuthLayout extends StatelessWidget {
  const _AuthLayout({super.key, required this.card});

  final Widget card;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: const Color(0xFF07090F),
      body: Stack(
        children: [
          const Positioned.fill(child: _Backdrop()),
          const SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: EdgeInsets.all(12),
                child: _LanguageButton(),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    children: [
                      const _AuthTitle(),
                      const SizedBox(height: 26),
                      LiquidGlass(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                        child: card,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        context.t(
                          'محفظتك بتتحفظ على حسابك، فتبان لك من أي جهاز.',
                          'Your portfolio is saved to your account, so it shows on any device.',
                        ),
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(
                          color: const Color(0xFF8E99AD),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The logo, the app's name and what it does.
class _AuthTitle extends StatelessWidget {
  const _AuthTitle({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        const DahabyLogo(size: 76),
        const SizedBox(height: 14),
        Text(
          context.t('دهبي', 'Dahaby'),
          style: text.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        Text(
          context.t(
            'بورصة الدهب والعملات في جيبك',
            'The gold & currency market in your pocket',
          ),
          style: text.bodyLarge?.copyWith(color: const Color(0xFFB9C2D3)),
        ),
      ],
    );
  }
}

/// Sign-up only: the picture, man or woman, and the name.
class _SignUpExtras extends StatelessWidget {
  const _SignUpExtras({
    super.key,
    required this.gender,
    required this.photo,
    required this.name,
    required this.onGender,
    required this.onPhoto,
  });

  final String? gender;
  final Uint8List? photo;
  final TextEditingController name;
  final ValueChanged<String> onGender;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          _ProfileStart(
            gender: gender,
            photo: photo,
            onGender: onGender,
            onPhoto: onPhoto,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('auth-name'),
            controller: name,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            decoration: InputDecoration(
              labelText: context.t('اسمك', 'Your name'),
              prefixIcon: const Icon(LucideIcons.user),
            ),
            validator: (v) => (v ?? '').trim().isEmpty
                ? context.t('اكتب اسمك', 'Enter your name')
                : null,
          ),
        ],
      ),
    );
  }
}

class _EmailField extends StatelessWidget {
  const _EmailField({super.key, required this.controller});

  final TextEditingController controller;

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: const Key('auth-email'),
      controller: controller,
      keyboardType: TextInputType.emailAddress,
      textDirection: TextDirection.ltr,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email],
      decoration: InputDecoration(
        labelText: context.t('الإيميل', 'Email'),
        prefixIcon: const Icon(LucideIcons.mail),
      ),
      validator: (v) => _emailPattern.hasMatch((v ?? '').trim())
          ? null
          : context.t('الإيميل مش مظبوط', 'This email is not valid'),
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    super.key,
    required this.controller,
    required this.hidden,
    required this.register,
    required this.onToggleHidden,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool hidden;
  final bool register;
  final VoidCallback onToggleHidden;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: const Key('auth-password'),
      controller: controller,
      obscureText: hidden,
      textDirection: TextDirection.ltr,
      autofillHints: [
        register ? AutofillHints.newPassword : AutofillHints.password,
      ],
      onFieldSubmitted: (_) => onSubmitted(),
      decoration: InputDecoration(
        labelText: context.t('الباسورد', 'Password'),
        helperText: register
            ? context.t('8 حروف أو أكتر', '8 characters or more')
            : null,
        prefixIcon: const Icon(LucideIcons.lock),
        suffixIcon: IconButton(
          tooltip: hidden
              ? context.t('إظهار', 'Show')
              : context.t('إخفاء', 'Hide'),
          onPressed: onToggleHidden,
          icon: Icon(hidden ? LucideIcons.eye : LucideIcons.eyeOff),
        ),
      ),
      validator: (v) => (v ?? '').length < 8 && register
          ? context.t(
              'الباسورد لازم يكون 8 حروف أو أكتر',
              'Password needs at least 8 characters',
            )
          : (v ?? '').isEmpty
          ? context.t('اكتب الباسورد', 'Enter your password')
          : null,
    );
  }
}

/// The server's error, if any, and the gold button. Rebuilds with the sign-in
/// state.
class _SubmitArea extends StatelessWidget {
  const _SubmitArea({
    super.key,
    required this.register,
    required this.onSubmit,
  });

  final bool register;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AuthCubit>().state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.error != null) ...[
          const SizedBox(height: 14),
          _ErrorLine(state.error!),
        ],
        const SizedBox(height: 18),
        _GoldButton(
          key: const Key('auth-submit'),
          busy: state.busy,
          label: register
              ? context.t('اعمل حسابك', 'Create account')
              : context.t('ادخل', 'Sign in'),
          onPressed: onSubmit,
        ),
      ],
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    super.key,
    required this.register,
    required this.onChanged,
  });

  final bool register;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget side(String label, bool value) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: register == value ? Brand.ink : const Color(0xFFB9C2D3),
            ),
          ),
        ),
      ),
    );
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: register
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: Container(
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  gradient: Brand.goldGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          Row(
            children: [
              side(context.t('دخول', 'Sign in'), false),
              side(context.t('حساب جديد', 'New account'), true),
            ],
          ),
        ],
      ),
    );
  }
}

class _GoldButton extends StatelessWidget {
  const _GoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: Brand.goldGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Brand.gold.withValues(alpha: 0.4),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: busy ? null : onPressed,
          child: SizedBox(
            height: 54,
            child: Center(
              child: busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Brand.ink,
                      ),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        color: Brand.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFF5C5C).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.circleAlert,
            color: Color(0xFFFF7A7A),
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFFFFB3B3)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Glowing gold and blue light behind the glass.
class _Backdrop extends StatelessWidget {
  const _Backdrop({super.key});

  @override
  Widget build(BuildContext context) {
    Widget glow(Alignment at, Color color, double size) => Align(
      alignment: at,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
    return Stack(
      children: [
        glow(const Alignment(1.2, -1.1), const Color(0x88E8B84A), 520),
        glow(const Alignment(-1.3, 0.2), const Color(0x553B82F6), 460),
        glow(const Alignment(0.8, 1.3), const Color(0x66C99416), 420),
      ],
    );
  }
}

/// Shown while the saved sign-in is checked.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF07090F),
      body: Center(child: DahabyLogo(size: 76)),
    );
  }
}

/// Switches between العربية and English before signing in.
class _LanguageButton extends StatelessWidget {
  const _LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LocaleCubit?>();
    if (cubit == null) return const SizedBox.shrink();
    final en = context.isEn;
    return TextButton.icon(
      key: const Key('auth-language'),
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.08),
        shape: const StadiumBorder(),
      ),
      onPressed: () => cubit.set(en ? 'ar' : 'en'),
      icon: const Icon(LucideIcons.globe, size: 18),
      label: Text(en ? 'العربية' : 'English'),
    );
  }
}

/// Sign-up: a photo (optional) and man or woman, so the account starts with
/// a face that looks like its owner.
class _ProfileStart extends StatelessWidget {
  const _ProfileStart({
    super.key,
    required this.gender,
    required this.photo,
    required this.onGender,
    required this.onPhoto,
  });

  final String? gender;
  final Uint8List? photo;
  final ValueChanged<String> onGender;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _PhotoButton(gender: gender, photo: photo, onTap: onPhoto),
        const SizedBox(width: 12),
        Expanded(
          child: _GenderChoice(
            gender: gender,
            photo: photo,
            onGender: onGender,
          ),
        ),
      ],
    );
  }
}

/// The round picture: the photo, the 3D face, or a camera to add one.
class _PhotoButton extends StatelessWidget {
  const _PhotoButton({
    super.key,
    required this.gender,
    required this.photo,
    required this.onTap,
  });

  final String? gender;
  final Uint8List? photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bytes = photo;
    return GestureDetector(
      key: const Key('auth-photo'),
      onTap: onTap,
      child: SizedBox.square(
        dimension: 68,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 68,
              height: 68,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
                border: Border.all(
                  color: Brand.gold.withValues(alpha: 0.8),
                  width: 2,
                ),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: bytes != null
                    ? ClipOval(
                        key: const ValueKey('photo'),
                        child: Image.memory(
                          bytes,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      )
                    : gender != null
                    ? CartoonAvatar(
                        key: ValueKey(gender),
                        index: defaultCartoon('', gender),
                        size: 64,
                      )
                    : const Icon(LucideIcons.camera, color: Brand.gold),
              ),
            ),
            if (bytes != null || gender != null)
              const PositionedDirectional(
                end: -2,
                bottom: -2,
                child: _CameraBadge(),
              ),
          ],
        ),
      ),
    );
  }
}

/// The small gold camera on the picture's corner.
class _CameraBadge extends StatelessWidget {
  const _CameraBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Brand.gold,
        border: Border.all(color: Colors.black, width: 2),
      ),
      child: const Icon(LucideIcons.camera, size: 12, color: Colors.black),
    );
  }
}

/// A hint line and the man / woman chips.
class _GenderChoice extends StatelessWidget {
  const _GenderChoice({
    super.key,
    required this.gender,
    required this.photo,
    required this.onGender,
  });

  final String? gender;
  final Uint8List? photo;
  final ValueChanged<String> onGender;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          photo != null
              ? context.t('صورة حلوة!', 'Nice photo!')
              : gender != null
              ? context.t(
                  'دي صورتك، أو دوس عليها وحط صورتك',
                  'This is your picture, or tap to add your photo',
                )
              : context.t(
                  'انت راجل ولا ست؟ وحط صورتك لو حابب',
                  'Man or woman? Add a photo if you like',
                ),
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final (value, ar, en) in const [
              ('m', 'راجل', 'Man'),
              ('f', 'ست', 'Woman'),
            ]) ...[
              ChoiceChip(
                key: Key('auth-gender-$value'),
                label: Text(context.t(ar, en)),
                selected: gender == value,
                showCheckmark: false,
                selectedColor: Brand.gold,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: gender == value ? Colors.black : Colors.white,
                ),
                onSelected: (_) => onGender(value),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ],
    );
  }
}
