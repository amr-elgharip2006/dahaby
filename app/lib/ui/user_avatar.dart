import 'package:flutter/material.dart';

import '../data/auth_repository.dart';

/// 3D faces from Microsoft's Fluent Emoji (MIT licence, see
/// assets/FLUENT_EMOJI_LICENSE.txt), each on its own soft background.
const _backgrounds = [
  [Color(0xFFFFE7B8), Color(0xFFF6C36B)],
  [Color(0xFFFFD6DE), Color(0xFFF59AB0)],
  [Color(0xFFD7E8FF), Color(0xFF8DB8F5)],
  [Color(0xFFE6DBFF), Color(0xFFB49AF2)],
  [Color(0xFFD5F2E3), Color(0xFF86D3AA)],
  [Color(0xFFFFE0CC), Color(0xFFF5A97A)],
  [Color(0xFFCFF0F5), Color(0xFF7FCBD9)],
  [Color(0xFFFFF0C2), Color(0xFFF0CF5E)],
  [Color(0xFFDDE3EC), Color(0xFFA9B6C9)],
  [Color(0xFFFFDDE8), Color(0xFFEE9DBB)],
  [Color(0xFFE0F0D2), Color(0xFFA6D27F)],
  [Color(0xFFE8DDF6), Color(0xFFC1A5E8)],
];

/// How many faces there are to pick from.
const cartoonCount = 20;

/// The faces of men and of women, so a new account gets one that fits.
/// The first of each is the portrait a new man or woman starts with.
const maleCartoons = [18, 0, 3, 5, 8, 10, 11, 12, 13, 14];
const femaleCartoons = [19, 1, 2, 4, 6, 7, 9, 15, 16, 17];

/// Faces 18 and 19 are full portraits (a young man and a young woman), not
/// Fluent figures, so they fill the circle.
const _portraits = {18, 19};

/// The faces in the order the picker shows them: the user's own kind first.
List<int> cartoonsFor(String? gender) => switch (gender) {
  'f' => [...femaleCartoons, ...maleCartoons],
  'm' => [...maleCartoons, ...femaleCartoons],
  _ => [for (var i = 0; i < cartoonCount; i++) i],
};

/// The face a user gets until they choose: the portrait of their gender, or,
/// when it is unknown, a 3D figure picked from their id (so it stays the same
/// on every device).
int defaultCartoon(String userId, [String? gender]) {
  var h = 0;
  for (final c in userId.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return switch (gender) {
    'f' => femaleCartoons.first,
    'm' => maleCartoons.first,
    _ => h % 18,
  };
}

int cartoonOf(User user) {
  final chosen = user.avatar;
  if (chosen != null && chosen.startsWith('c')) {
    final i = int.tryParse(chosen.substring(1));
    if (i != null && i >= 0 && i < cartoonCount) return i;
  }
  return defaultCartoon(user.id, user.gender);
}

/// The user's picture: their photo if they set one, else their cartoon.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    this.size = 40,
    this.ring = false,
  });

  final User user;
  final double size;

  /// A gold ring around it, for the account button.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final photo = user.photo;
    final Widget face = photo != null
        ? ClipOval(
            child: Image.memory(
              photo,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  CartoonAvatar(index: cartoonOf(user), size: size),
            ),
          )
        : CartoonAvatar(index: cartoonOf(user), size: size);
    if (!ring) return face;
    return Container(
      padding: EdgeInsets.all(size * 0.06),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFF6DC8C), Color(0xFFC99416)],
        ),
      ),
      child: face,
    );
  }
}

/// A 3D cartoon person in a circle.
class CartoonAvatar extends StatelessWidget {
  const CartoonAvatar({super.key, required this.index, this.size = 40});

  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    final i = index % cartoonCount;
    if (_portraits.contains(i)) {
      return ClipOval(
        child: Image.asset(
          'assets/avatars/c$i.jpg',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
        ),
      );
    }
    final bg = _backgrounds[i % _backgrounds.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: bg,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        // The figures are drawn with their shoulders at the bottom edge.
        padding: EdgeInsets.fromLTRB(size * 0.08, size * 0.12, size * 0.08, 0),
        child: Image.asset(
          'assets/avatars/c$i.png',
          fit: BoxFit.contain,
          alignment: Alignment.bottomCenter,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}
