import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_typography.dart';

/// A labelled text field, drawn the way the Figma auth card draws one: the
/// label sits *above* the box as its own 14pt line, not as a floating Material
/// label inside it.
///
/// The theme already styles the box; this adds the external label, the
/// optional password toggle, and the required-marker — the three things every
/// form in the app repeats.
class AzField extends StatefulWidget {
  const AzField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.helper,
    this.required = false,
    this.obscure = false,
    this.enabled = true,
    this.readOnly = false,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.maxLines = 1,
    this.maxLength,
    this.prefixIcon,
    this.suffix,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.autofillHints,
    this.focusNode,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helper;
  final bool required;

  /// Renders as a password field and adds the show/hide toggle.
  final bool obscure;

  final bool enabled;
  final bool readOnly;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;

  /// Restricts what can be typed at all, rather than reporting it afterwards.
  /// [keyboardType] only chooses which on-screen keyboard appears — it does not
  /// stop a hardware keyboard, a paste, or an autofill from putting anything in
  /// the box.
  final List<TextInputFormatter>? inputFormatters;

  final int maxLines;
  final int? maxLength;
  final IconData? prefixIcon;

  /// A trailing widget. Ignored when [obscure] is true — the visibility toggle
  /// owns that slot, and two controls stacked there is how you get a field
  /// nobody can read or clear.
  final Widget? suffix;

  final String? Function(String?)? validator;
  final void Function(String)? onChanged;
  final void Function(String)? onSubmitted;
  final VoidCallback? onTap;
  final Iterable<String>? autofillHints;
  final FocusNode? focusNode;

  @override
  State<AzField> createState() => _AzFieldState();
}

class _AzFieldState extends State<AzField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final labelStyle = AppText.scaled(AppText.label, isTablet);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(
            TextSpan(
              text: widget.label,
              style: labelStyle,
              children: widget.required
                  ? const [
                      TextSpan(
                        text: ' *',
                        style: TextStyle(color: AppColors.danger),
                      ),
                    ]
                  : null,
            ),
          ),
        ),
        TextFormField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          obscureText: widget.obscure && !_visible,
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          textCapitalization: widget.textCapitalization,
          inputFormatters: widget.inputFormatters,
          maxLines: widget.obscure ? 1 : widget.maxLines,
          maxLength: widget.maxLength,
          autofillHints: widget.autofillHints,
          validator: widget.validator,
          onChanged: widget.onChanged,
          onFieldSubmitted: widget.onSubmitted,
          onTap: widget.onTap,
          style: AppText.scaled(
            AppText.body.copyWith(
              color: widget.enabled ? AppColors.ink : AppColors.inkFaint,
            ),
            isTablet,
          ),
          decoration: InputDecoration(
            hintText: widget.hint,
            helperText: widget.helper,
            // The theme's counter would push every field 20pt taller for a
            // number only two screens care about.
            counterText: '',
            prefixIcon: widget.prefixIcon == null
                ? null
                : Icon(widget.prefixIcon, size: 20),
            suffixIcon: _suffix(),
          ),
        ),
      ],
    );
  }

  Widget? _suffix() {
    if (widget.obscure) {
      return IconButton(
        icon: Icon(
          _visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 20,
        ),
        tooltip: _visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
        onPressed: () => setState(() => _visible = !_visible),
      );
    }
    return widget.suffix;
  }
}

/// A read-only field that opens a picker instead of a keyboard — a date, a
/// time, a group. Looks identical to [AzField] so a form does not visibly
/// change texture halfway down.
class AzPickerField extends StatelessWidget {
  const AzPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.icon = Icons.expand_more,
    this.placeholder,
    this.enabled = true,
  });

  final String label;

  /// The chosen value, or null when nothing has been chosen yet.
  final String? value;

  final VoidCallback onTap;
  final IconData icon;
  final String? placeholder;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final hasValue = value != null && value!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: AppText.scaled(AppText.label, isTablet)),
        ),
        InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InputDecorator(
            isEmpty: !hasValue,
            decoration: InputDecoration(
              enabled: enabled,
              suffixIcon: Icon(icon, size: 20),
            ),
            child: Text(
              hasValue ? value! : (placeholder ?? ''),
              style: AppText.scaled(
                AppText.body.copyWith(
                  color: hasValue ? AppColors.ink : AppColors.inkFaint,
                ),
                isTablet,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
