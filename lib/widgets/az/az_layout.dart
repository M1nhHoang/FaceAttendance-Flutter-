import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_typography.dart';
import 'az_button.dart';

/// A white page: the list, form and settings screens.
///
/// It caps the content column at [AppBreakpoint.maxContentWidth] and centres
/// it, which is the whole tablet story for these screens — a settings form
/// stretched across 1024pt is a line length nobody can read.
class AzPage extends StatelessWidget {
  const AzPage({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions,
    this.leading,
    this.bottom,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.padded = true,
    this.scrollable = false,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget>? actions;
  final Widget? leading;

  /// A tab bar or filter row pinned under the title.
  final PreferredSizeWidget? bottom;

  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;

  /// False when the body is a list that must bleed to the screen edges.
  final bool padded;

  /// True wraps the body in a scroll view. Leave false for a body that already
  /// scrolls (a ListView), or the inner list loses its viewport.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final gutter = isTablet ? AppSpace.gutterTablet : AppSpace.gutter;

    Widget body = child;
    if (padded) {
      body = Padding(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, AppSpace.xxl),
        child: body,
      );
    }
    if (scrollable) {
      body = SingleChildScrollView(child: body);
    }
    // topCenter, not center: this exists to centre the capped column
    // HORIZONTALLY on a wide screen. A plain `Center` also centres vertically,
    // which pushes a short page -- the settings list, a two-field form -- into
    // the middle of the screen with a band of nothing above the first heading.
    body = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoint.maxContentWidth,
        ),
        child: body,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        leading: leading,
        titleSpacing: leading == null ? gutter : 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: AppText.scaled(AppText.headingMd, isTablet)),
            if (subtitle != null) Text(subtitle!, style: AppText.meta),
          ],
        ),
        actions: [
          ...?actions,
          SizedBox(width: gutter - AppSpace.sm),
        ],
        bottom: bottom,
      ),
      body: SafeArea(top: false, child: body),
      floatingActionButton: _liftedFab(context),
      bottomNavigationBar: bottomNavigationBar,
    );
  }

  /// Raise the action button clear of whatever is drawn beneath this page.
  ///
  /// This `Scaffold` is nested: as a tab body it sits inside the shell, which
  /// draws its navigation bar over the tab with `extendBody: true`. Flutter
  /// positions a floating action button from `viewPadding`, and the outer
  /// Scaffold zeroes `viewPadding.bottom` for its body slot while restoring
  /// `padding.bottom` to the bar's height -- so an unpadded button lands 16pt
  /// off the physical screen bottom, completely behind a ~90pt bar, and every
  /// tap on it hits a navigation tab instead. That is exactly what happened to
  /// the roster's "add employee" button, the only route to account creation.
  ///
  /// The difference between the two insets is the part Flutter has not already
  /// accounted for: inside a tab it is the bar's height, and on an ordinary
  /// pushed route it is zero, so this cannot double-count the gesture inset.
  Widget? _liftedFab(BuildContext context) {
    if (floatingActionButton == null) return null;
    final mq = MediaQuery.of(context);
    final clearance = (mq.padding.bottom - mq.viewPadding.bottom).clamp(
      0.0,
      double.infinity,
    );
    if (clearance == 0) return floatingActionButton;
    return Padding(
      padding: EdgeInsets.only(bottom: clearance),
      child: floatingActionButton,
    );
  }
}

/// A titled group of rows on a white page. The visual unit the settings and
/// detail screens are built from.
class AzSection extends StatelessWidget {
  const AzSection({
    super.key,
    required this.children,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(AppSpace.lg),
  });

  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xs,
              AppSpace.xl,
              AppSpace.xs,
              AppSpace.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title!.toUpperCase(),
                    style: AppText.chip.copyWith(color: AppColors.inkFaint),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.borderFaint),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// The state a list is in when it has loaded and there is nothing to show.
///
/// Distinct from an error on purpose: "no records today" is a normal answer and
/// should not look like a failure, so it gets no red and no retry unless the
/// caller asks for one.
class AzEmpty extends StatelessWidget {
  const AzEmpty({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpace.xxl,
          vertical: compact ? AppSpace.xl : AppSpace.section,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 32 : 44, color: AppColors.border),
            SizedBox(height: compact ? AppSpace.sm : AppSpace.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: AppColors.inkFaint),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpace.sm),
              AzLink(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// A failed load, with the retry the user needs to get out of it.
///
/// [message] is the server's own text wherever one was returned: it
/// distinguishes a wrong password from a deactivated account from an
/// unreachable host, and a generic "Đã có lỗi xảy ra" throws that away.
class AzError extends StatelessWidget {
  const AzError({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Thử lại',
    this.compact = false,
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpace.xxl,
          vertical: compact ? AppSpace.lg : AppSpace.section,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: compact ? 28 : 40,
              color: AppColors.danger,
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: AppColors.inkMuted),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpace.sm),
              AzLink(
                label: retryLabel,
                icon: Icons.refresh,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// An inline banner for a failure that must not replace what is already on
/// screen — a background refresh that failed while the previous data is still
/// perfectly good to look at.
class AzBanner extends StatelessWidget {
  const AzBanner({
    super.key,
    required this.message,
    this.tone = AzBannerTone.danger,
    this.onDismiss,
  });

  final String message;
  final AzBannerTone tone;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, icon) = switch (tone) {
      AzBannerTone.danger => (
        AppColors.danger,
        AppColors.dangerSoft,
        Icons.error_outline,
      ),
      AzBannerTone.warning => (
        AppColors.warning,
        AppColors.warningSoft,
        Icons.warning_amber_outlined,
      ),
      AzBannerTone.info => (
        AppColors.info,
        AppColors.infoSoft,
        Icons.info_outline,
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              message,
              style: AppText.meta.copyWith(color: AppColors.inkMuted),
            ),
          ),
          if (onDismiss != null)
            GestureDetector(
              onTap: onDismiss,
              child: Icon(Icons.close, size: 16, color: fg),
            ),
        ],
      ),
    );
  }
}

enum AzBannerTone { danger, warning, info }
