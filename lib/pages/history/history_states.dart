import 'package:flutter/material.dart';

import '../../widgets/widgets.dart';

/// What stands where a month will be, while it loads.
class HistoryWaiting extends StatelessWidget {
  const HistoryWaiting({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 240,
      child: Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: AppPalette.accent,
          ),
        ),
      ),
    );
  }
}

/// A month could not be loaded: what the server said, and a way to ask again.
class HistoryFailed extends StatelessWidget {
  const HistoryFailed({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppType.body.copyWith(color: AppPalette.ink3),
          ),
          AzActionButton(
            label: 'Thử lại',
            icon: AzIcons.refresh,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

/// A line of text where a list would be: nobody to list, or nothing found.
///
/// It says what is so and nothing more. A sentence about why, or what to do, is a
/// caption, and a screen in this app has none (3.2.1).
class HistoryEmpty extends StatelessWidget {
  const HistoryEmpty(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AppType.body.copyWith(color: AppPalette.ink3),
      ),
    );
  }
}
