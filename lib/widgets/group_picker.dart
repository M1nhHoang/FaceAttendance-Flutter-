import 'package:flutter/material.dart';

import '../api/api.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_typography.dart';
import 'az/az_layout.dart';

/// Pick the work group a person belongs to.
///
/// Replaces the free-text "Nhóm" field. v1 let whoever registered an account
/// type the team by hand, and the live data came out as AI / HR / Accounting /
/// BIM / Dev1 / AZ plus a NULL -- six spellings for three real groups, none of
/// them selectable and none validated.
///
/// The group is not a label. `employees.group_id` decides which work policy
/// judges the person, so a wrong one changes what their attendance record says;
/// `employees.team` is only its display name and the server now derives it from
/// the group rather than accepting one. That is why this offers a closed list
/// read from the server instead of a text field.
class GroupPicker extends StatefulWidget {
  final int? initialGroupId;
  final ValueChanged<WorkGroup?> onChanged;
  final bool enabled;

  const GroupPicker({
    super.key,
    required this.onChanged,
    this.initialGroupId,
    this.enabled = true,
  });

  @override
  State<GroupPicker> createState() => _GroupPickerState();
}

class _GroupPickerState extends State<GroupPicker> {
  List<WorkGroup> _groups = const [];
  int? _selectedId;
  bool _isLoading = true;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialGroupId;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
    });
    try {
      final groups = await Api.policies.groups();
      if (!mounted) return;
      setState(() {
        _groups = groups;
        // A group that was deleted, or one this account cannot see, would leave
        // the dropdown with a value absent from its items -- which is an assert
        // in DropdownButtonFormField, not a graceful fallback. Drop the stale id
        // instead and let the field read as unset.
        if (_selectedId != null &&
            !groups.any((group) => group.id == _selectedId)) {
          _selectedId = null;
          widget.onChanged(null);
        }
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpace.lg),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorText != null) {
      return AzError(message: _errorText!, onRetry: _load, compact: true);
    }

    final isTablet = AppBreakpoint.isTablet(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The label sits above the box as its own line, the way AzField draws
        // one, so a form does not visibly change texture at this row.
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Nhóm',
            style: AppText.scaled(AppText.label, isTablet),
          ),
        ),
        DropdownButtonFormField<int?>(
          initialValue: _selectedId,
          isExpanded: true,
          style: AppText.scaled(AppText.body, isTablet),
          icon: const Icon(Icons.expand_more, size: 20),
          iconEnabledColor: AppColors.inkFaint,
          dropdownColor: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.groups, size: 20),
          ),
          items: [
            // Explicitly offered, not just the absence of a choice. An employee
            // with no group is governed by the default group's policy, which is
            // a real and reasonable state -- but it has to be chosen rather than
            // fallen into, or nobody can tell "not decided yet" from "decided:
            // the default".
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('Theo mặc định'),
            ),
            for (final group in _groups)
              if (!group.isDefault)
                DropdownMenuItem<int?>(
                  value: group.id,
                  child: Text(group.name),
                ),
          ],
          onChanged: widget.enabled
              ? (value) {
                  setState(() => _selectedId = value);
                  widget.onChanged(
                    value == null
                        ? null
                        : _groups.firstWhere((group) => group.id == value),
                  );
                }
              : null,
        ),
      ],
    );
  }
}
