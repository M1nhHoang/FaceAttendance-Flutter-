import 'package:flutter/material.dart';

import '../../api/api.dart';
import 'staff_question.dart';
import 'staff_rules.dart';

/// Asks whether to deactivate [employee], and does it when the answer is yes
/// (`DELETE /employees/<id>`). Answers true when the person was deactivated
/// (decisions D84 and D91).
///
/// A sheet on a phone and a dialog on a tablet, both a [StaffQuestion]. The request
/// is made inside the question and not after it is closed, for two reasons. The
/// question stays up, with its button spinning, until the server has answered, so a
/// refusal ("only an admin may deactivate an admin") is read where the question was
/// asked and a second tap cannot send a second request. And the list page reads the
/// roster again when a screen that was opened over it closes (decision D69): closing
/// this one after the change is the moment the new roster is right, and closing it
/// before would read the person as they still were.
///
/// While the request is on its way the question cannot be closed: not by "Huỷ", the
/// Back key or a tap outside, which the question holds back, and not by pulling the
/// sheet down, which it cannot hold back and so does not allow. The request is an
/// attempt that lives outside the question, so that even a question that was closed
/// some other way would not lose the answer: this waits for it and answers what the
/// server said.
///
/// It asks and does not explain. The old screen said that the person would no
/// longer be recognised and that their face would be deleted; the new one says
/// nothing under the question, because the interface carries no explanatory lines
/// (rule 3.2.1). What the server does is the same: the account stops, its face
/// rows are deleted, the attendance history stays.
Future<bool> showStaffDeactivate(BuildContext context, Employee employee) {
  final name = employee.displayName;
  final attempt = StaffAttempt(() async {
    try {
      await Api.employees.deactivate(employee.id);
      return null;
    } on ApiException catch (error) {
      return staffErrorText(error);
    }
  });
  return showStaffQuestion(
    context,
    title: 'Vô hiệu hoá',
    sheetTitle: 'Vô hiệu hoá $name?',
    subtitle: name,
    cancelLabel: 'Huỷ',
    confirmLabel: 'Vô hiệu hoá',
    danger: true,
    attempt: attempt,
  );
}
