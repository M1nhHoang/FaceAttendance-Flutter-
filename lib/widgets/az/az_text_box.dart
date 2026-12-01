import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon.dart';
import 'az_icons.dart';

/// The label over a form box: "Họ tên", with a red asterisk after it when the
/// box is required. 13/18, weight 500.
class AzBoxLabel extends StatelessWidget {
  const AzBoxLabel(this.label, {super.key, this.required = false});

  final String label;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: label,
        children: [
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppPalette.dangerAlert),
            ),
        ],
      ),
      style: AppType.fieldLabel,
    );
  }
}

/// The frame every form box shares: 44 tall, a grey border, 12 radius, an icon in
/// front and room for a button at the back.
///
/// The border says the state: grey at rest, blue while it has the focus, red when
/// the box has an error.
class _BoxFrame extends StatelessWidget {
  const _BoxFrame({
    required this.child,
    this.leading,
    this.trailing,
    this.focused = false,
    this.hasError = false,
    this.enabled = true,
    this.onTap,
  });

  final Widget child;
  final AzIconData? leading;
  final Widget? trailing;
  final bool focused;
  final bool hasError;
  final bool enabled;

  /// Makes the whole box a button, for [AzSelectBox].
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final border = hasError
        ? AppPalette.dangerAlert
        : focused
        ? AppPalette.accent
        : AppPalette.lineStrong;

    // A Material with the shape, not a decorated Container, so that the ripple
    // of a tapped select box is drawn above the fill instead of hidden behind it.
    return Material(
      color: enabled ? AppPalette.surface : AppPalette.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border, width: focused ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 44,
          // A trailing button is 36 square and sits 4 from the edge, so the
          // text does not have to give up the full 12 there.
          padding: EdgeInsets.only(left: 12, right: trailing == null ? 12 : 4),
          child: Row(
            children: [
              if (leading != null) ...[
                AzIcon(leading!, size: 18, color: AppPalette.ink4),
                const SizedBox(width: 10),
              ],
              Expanded(child: child),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

/// A single line of typed text with its label above it, as the forms of the
/// staff screens draw it.
///
/// The error is a line under the box in red, short and in plain words
/// ("Mã không hợp lệ."), not a paragraph. A box with an error also turns its
/// border red, so the line is not the only thing that says which box it is about.
class AzTextBox extends StatefulWidget {
  const AzTextBox({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.icon,
    this.trailing,
    this.hint,
    this.required = false,
    this.obscure = false,
    this.enabled = true,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.autocorrect = true,
    this.enableSuggestions = true,
  });

  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// In front of the text, in grey.
  final AzIconData? icon;

  /// At the back of the box: usually an `AzIconTile` that shows the password.
  final Widget? trailing;
  final String? hint;
  final bool required;
  final bool obscure;
  final bool enabled;

  /// Null or empty draws no error.
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;

  /// What shapes the text as it is typed: a mask for a time, say.
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// The keyboard's corrections and its word suggestions, on by default as a text
  /// field has them. Off for what is not a word of a language: a login name, which
  /// the keyboard would capitalise or "correct" into another name, and a password,
  /// which it would learn and offer back.
  final bool autocorrect;
  final bool enableSuggestions;

  @override
  State<AzTextBox> createState() => _AzTextBoxState();
}

class _AzTextBoxState extends State<AzTextBox> {
  FocusNode? _own;

  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(AzTextBox old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _own)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _own?.dispose();
    super.dispose();
  }

  void _onFocus() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final error = widget.errorText;
    final hasError = error != null && error.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AzBoxLabel(widget.label, required: widget.required),
        const SizedBox(height: 6),
        _BoxFrame(
          leading: widget.icon,
          trailing: widget.trailing,
          focused: _focus.hasFocus,
          hasError: hasError,
          enabled: widget.enabled,
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            enabled: widget.enabled,
            obscureText: widget.obscure,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            inputFormatters: widget.inputFormatters,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            autocorrect: widget.autocorrect,
            enableSuggestions: widget.enableSuggestions,
            cursorColor: AppPalette.accent,
            style: AppType.field,
            // Every border off by name: the app theme gives an input an outline
            // through `enabledBorder`, which `InputBorder.none` alone does not
            // override.
            decoration: InputDecoration(
              isCollapsed: true,
              filled: false,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              hintText: widget.hint,
              hintStyle: AppType.field.copyWith(color: AppPalette.ink4),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Text(
            error,
            style: AppType.dialogSubtitle.copyWith(
              color: AppPalette.dangerAlert,
            ),
          ),
        ],
      ],
    );
  }
}

/// A box that shows a chosen value and opens a list when tapped: the group, the
/// position and the role of a person.
///
/// It holds no state and shows no list itself. The screen owns the choice and
/// what opens; this draws the closed box, with a chevron at the back.
class AzSelectBox extends StatelessWidget {
  const AzSelectBox({
    super.key,
    required this.label,
    required this.onTap,
    this.value,
    this.hint,
    this.icon,
    this.required = false,
    this.errorText,
  });

  final String label;
  final VoidCallback? onTap;

  /// The chosen value, or null when nothing is chosen.
  final String? value;

  /// Shown, greyed, while there is no [value].
  final String? hint;
  final AzIconData? icon;
  final bool required;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final chosen = value != null && value!.isNotEmpty;
    final error = errorText;
    final hasError = error != null && error.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AzBoxLabel(label, required: required),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          enabled: onTap != null,
          child: _BoxFrame(
            leading: icon,
            hasError: hasError,
            enabled: onTap != null,
            onTap: onTap,
            trailing: const Padding(
              padding: EdgeInsets.only(right: 8),
              child: AzIcon(
                AzIcons.chevronDown,
                size: 18,
                color: AppPalette.ink4,
              ),
            ),
            child: Text(
              chosen ? value! : (hint ?? ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.field.copyWith(
                color: chosen ? AppPalette.ink : AppPalette.ink4,
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Text(
            error,
            style: AppType.dialogSubtitle.copyWith(
              color: AppPalette.dangerAlert,
            ),
          ),
        ],
      ],
    );
  }
}
