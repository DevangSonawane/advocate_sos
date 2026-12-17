import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'buttons.dart';

enum Tone { neutral, navy, green, amber, red, brass }

(Color, Color) toneColors(Tone t) => switch (t) {
      Tone.neutral => (AppColors.surfaceSunk, AppColors.ink2),
      Tone.navy => (AppColors.navySoft, AppColors.navy),
      Tone.green => (AppColors.greenSoft, AppColors.green),
      Tone.amber => (AppColors.amberSoft, AppColors.amber),
      Tone.red => (AppColors.oxbloodSoft, AppColors.oxblood),
      Tone.brass => (AppColors.brassSoft, AppColors.brass),
    };

/// Small status pill. `dot` shows a leading status dot.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.tone = Tone.neutral, this.dot = false, this.icon});
  final String text;
  final Tone tone;
  final bool dot;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[Container(width: 6, height: 6, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)), const SizedBox(width: 6)],
          if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 4)],
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: fg, fontWeight: FontWeight.w600, fontSize: 11.5))),
        ],
      ),
    );
  }
}

/// Selectable filter chip.
class ChoiceChipX extends StatelessWidget {
  const ChoiceChipX(this.label, {super.key, required this.selected, this.onTap, this.icon, this.count});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink;
    return Pressable(
      onTap: onTap ?? () {},
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.navy : AppColors.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? AppColors.navy : AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 6)],
            Text(label, style: AppText.label.copyWith(color: fg, fontWeight: FontWeight.w500)),
            if (count != null) ...[
              const SizedBox(width: 6),
              Text('$count', style: AppText.label.copyWith(color: selected ? Colors.white70 : AppColors.ink3, fontWeight: FontWeight.w500)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Horizontally scrolling row of chips.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.labels, required this.selected, required this.onSelect, this.counts});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final List<int?>? counts;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          scrollDirection: Axis.horizontal,
          itemCount: labels.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => ChoiceChipX(labels[i], selected: i == selected, onTap: () => onSelect(i), count: counts?[i]),
        ),
      );
}

/// Monogram avatar with optional verified seal.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 44, this.verified = false, this.hue, this.photoUrl, this.photoCacheKey, this.photo});
  final String name;
  final double size;
  final bool verified;
  final int? hue;

  /// Profile photo link; initials show while it loads or if it fails.
  final String? photoUrl;

  /// Stable cache key for [photoUrl] (the link without its expiring token).
  final String? photoCacheKey;

  /// A local photo (e.g. just picked), shown instead of [photoUrl].
  final ImageProvider? photo;

  static const _palette = [
    (Color(0xFFE8E2D6), Color(0xFF5B4A2E)),
    (Color(0xFFDDE3EC), Color(0xFF26385C)),
    (Color(0xFFE3E9E2), Color(0xFF2E5640)),
    (Color(0xFFEFE0DC), Color(0xFF6E2A22)),
    (Color(0xFFE6E1EC), Color(0xFF443761)),
    (Color(0xFFF0E7D2), Color(0xFF6B5016)),
  ];

  String get initials {
    final parts = name.replaceAll(RegExp(r'^(Adv\.|Dr\.|Mr\.|Ms\.)\s*'), '').trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _palette[(hue ?? name.codeUnits.fold<int>(0, (a, b) => a + b)) % _palette.length];
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: _photo(
              Text(initials, style: AppText.serifTitle.copyWith(fontSize: size * 0.38, color: fg, height: 1, fontWeight: FontWeight.w500, letterSpacing: 0)),
            ),
          ),
          if (verified)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                padding: const EdgeInsets.all(1.5),
                decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                child: Icon(LucideIcons.badgeCheck, size: (size * 0.32).clamp(12, 20), color: AppColors.brass),
              ),
            ),
        ],
      ),
    );
  }
}

extension on Avatar {
  Widget _photo(Widget initials) {
    if (photo != null) return Image(image: photo!, width: size, height: size, fit: BoxFit.cover);
    if (photoUrl == null) return initials;
    return CachedNetworkImage(
      imageUrl: photoUrl!,
      cacheKey: photoCacheKey,
      width: size,
      height: size,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => Center(child: initials),
      errorWidget: (_, _, _) => Center(child: initials),
    );
  }
}

/// Inline "Verified advocate" mark.
class VerifiedMark extends StatelessWidget {
  const VerifiedMark({super.key, this.size = 14});
  final double size;
  @override
  Widget build(BuildContext context) => Icon(LucideIcons.badgeCheck, size: size, color: AppColors.brass);
}
