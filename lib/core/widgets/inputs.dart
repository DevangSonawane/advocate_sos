import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'buttons.dart';

/// Labelled text field.
class AppField extends StatelessWidget {
  const AppField({
    super.key,
    required this.label,
    this.hint,
    this.initial,
    this.prefix,
    this.suffix,
    this.maxLines = 1,
    this.keyboard,
    this.helper,
    this.mono = false,
    this.controller,
    this.obscure = false,
    this.onChanged,
    this.error,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.enabled = true,
    this.maxLength,
  });

  /// Typing stops here. Show the count with [helper].
  final int? maxLength;

  /// Shown under the field in red, with a red outline.
  final String? error;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool obscure;
  final ValueChanged<String>? onChanged;
  final String label;
  final String? hint;
  final String? initial;
  final Widget? prefix;
  final Widget? suffix;
  final int maxLines;
  final TextInputType? keyboard;
  final String? helper;
  final bool mono;
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.label.copyWith(color: AppColors.ink2)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: error != null ? AppColors.oxblood : AppColors.line)),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            crossAxisAlignment: maxLines > 1 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (prefix != null) ...[prefix!, const SizedBox(width: 10)],
              Expanded(
                child: TextFormField(
                  controller: controller,
                  initialValue: controller == null ? initial : null,
                  maxLines: maxLines,
                  keyboardType: keyboard,
                  obscureText: obscure,
                  onChanged: onChanged,
                  autofillHints: autofillHints,
                  textInputAction: textInputAction,
                  onFieldSubmitted: onSubmitted,
                  enabled: enabled,
                  inputFormatters: maxLength == null ? null : [LengthLimitingTextInputFormatter(maxLength)],
                  autocorrect: !obscure && keyboard != TextInputType.emailAddress,
                  style: mono ? AppText.mono.copyWith(fontSize: 15, color: AppColors.ink) : AppText.bodyStrong.copyWith(fontWeight: FontWeight.w400),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: AppText.body.copyWith(color: AppColors.ink4),
                    contentPadding: EdgeInsets.symmetric(vertical: maxLines > 1 ? 14 : 15),
                  ),
                ),
              ),
              if (suffix != null) ...[const SizedBox(width: 10), suffix!],
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error!, style: AppText.caption.copyWith(color: AppColors.oxblood)),
        ] else if (helper != null) ...[const SizedBox(height: 6), Text(helper!, style: AppText.caption)],
      ],
    );
  }
}

/// Picker-style field (non-editable, shows value + chevron).
class SelectField extends StatelessWidget {
  const SelectField({super.key, required this.label, required this.value, this.icon = LucideIcons.chevronDown, this.onTap, this.leading});
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final IconData? leading;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 8),
          Pressable(
            onTap: onTap ?? () {},
            scale: 0.99,
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
              child: Row(children: [
                if (leading != null) ...[Icon(leading, size: 17, color: AppColors.ink3), const SizedBox(width: 10)],
                Expanded(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong.copyWith(fontWeight: FontWeight.w400))),
                Icon(icon, size: 17, color: AppColors.ink3),
              ]),
            ),
          ),
        ],
      );
}

class SearchField extends StatelessWidget {
  const SearchField({super.key, this.hint = 'Search', this.trailing, this.controller, this.onChanged, this.onSubmitted, this.autofocus = false});
  final String hint;
  final Widget? trailing;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  @override
  Widget build(BuildContext context) => Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
        child: Row(children: [
          const Icon(LucideIcons.search, size: 17, color: AppColors.ink3),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              autofocus: autofocus,
              textInputAction: TextInputAction.search,
              style: AppText.body.copyWith(color: AppColors.ink),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: AppText.body.copyWith(color: AppColors.ink3),
              ),
            ),
          ),
          ?trailing,
        ]),
      );
}

/// iOS-styled switch row value.
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Transform.scale(
        scale: 0.85,
        child: Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeTrackColor: AppColors.navy,
          activeThumbColor: Colors.white,
          inactiveTrackColor: AppColors.lineStrong,
          inactiveThumbColor: Colors.white,
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      );
}
