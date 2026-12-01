import 'dart:typed_data';

// For NetworkImage.evict() only -- this layer otherwise knows nothing about
// widgets. Flutter's image cache is global and keyed on the URL, so the only
// place that can invalidate a face is the call that replaces it.
import 'package:flutter/widgets.dart';

import '../api_client.dart';
import '../models/employee.dart';
import '../models/enums.dart';
import '../models/json_read.dart';
import '../models/paged.dart';

/// `/employees` and face enrolment.
class EmployeeEndpoints {
  const EmployeeEndpoints(this._client);

  final ApiClient _client;

  /// The roster.
  ///
  /// Trimmed for an ordinary employee: id, code, name, position, team and whether
  /// a face is enrolled. Login names, roles, emails and phone numbers are returned
  /// only to a privileged caller, so check [Employee.isFullRecord] rather than
  /// assuming a null email means the field is empty.
  ///
  /// Paged by offset. `total` is the count matching the filter, so [Paged.hasMore]
  /// is the correct end-of-list test -- there is no page number to keep in step.
  Future<Paged<Employee>> list({
    bool includeInactive = false,
    int limit = 200,
    int offset = 0,
  }) async {
    final envelope = await _client.get(
      '/employees',
      query: {
        if (includeInactive) 'include_inactive': 'true',
        'limit': limit,
        'offset': offset,
      },
    );
    return Paged.fromEnvelope(
      envelope.list.map(Employee.fromJson).toList(),
      envelope.meta,
    );
  }

  /// One person in full. Allowed for yourself, or for anyone if privileged.
  Future<Employee> get(int employeeId) async =>
      Employee.fromJson((await _client.get('/employees/$employeeId')).object);

  /// Add someone. HR or admin.
  ///
  /// [employeeCode] is the payroll reference and is unique. Leave it null and
  /// the server issues the next sequential one, which is the normal path: typed
  /// codes are what let three separate v1 accounts share the code `001`, and
  /// that duplication is why the real v1 data cannot be imported as it stands.
  ///
  /// [phone] is required. A person with no [loginName] and no [password] exists
  /// and can be recognised at a kiosk but cannot sign in, and such a person
  /// often has no e-mail either -- so a number is the only way to reach whoever
  /// a check belongs to.
  Future<Employee> create({
    required String fullName,
    required String phone,
    String? employeeCode,
    String? loginName,
    String? password,
    Role role = Role.employee,
    int? groupId,
    String? email,
    String? position,
    String? team,
  }) async {
    final envelope = await _client.post(
      '/employees',
      body: {
        if (employeeCode != null && employeeCode.trim().isNotEmpty)
          'employee_code': employeeCode.trim(),
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        if (loginName != null && loginName.trim().isNotEmpty)
          'login_name': loginName.trim(),
        if (password != null && password.isNotEmpty) 'password': password,
        'role': role.wire,
        if (groupId != null) 'group_id': groupId,
        if (email != null && email.isNotEmpty) 'email': email,
        if (position != null && position.isNotEmpty) 'position': position,
        if (team != null && team.isNotEmpty) 'team': team,
      },
    );
    return Employee.fromJson(envelope.object);
  }

  /// Edit a profile. HR or admin only -- including the password field.
  ///
  /// Two rules the server enforces and the UI should mirror: only an admin may
  /// change a [role], and nobody may change their own, because otherwise an HR
  /// account promotes itself to admin through the ordinary profile-edit form.
  ///
  /// There is no self-service password change for an ordinary employee: this route
  /// requires HR or admin, so that screen must be reached through them.
  ///
  /// A null field is left out of the request and the server leaves it as it is,
  /// which is how a profile is edited a field at a time. That makes "no group"
  /// something a null [groupId] cannot say, so [clearGroup] sends `group_id: null`
  /// explicitly: the person is taken out of their group and the default policy
  /// governs them again. [groupId] wins over it if both are given.
  Future<Employee> update(
    int employeeId, {
    String? fullName,
    String? email,
    String? phone,
    String? position,
    String? team,
    int? groupId,
    bool clearGroup = false,
    Role? role,
    String? password,
  }) async {
    final envelope = await _client.patch(
      '/employees/$employeeId',
      body: {
        if (fullName != null) 'full_name': fullName,
        if (email != null) 'email': email,
        if (phone != null) 'phone': phone,
        if (position != null) 'position': position,
        if (team != null) 'team': team,
        if (groupId != null)
          'group_id': groupId
        else if (clearGroup)
          'group_id': null,
        if (role != null) 'role': role.wire,
        if (password != null && password.isNotEmpty) 'password': password,
      },
    );
    return Employee.fromJson(envelope.object);
  }

  /// Soft delete: the person stops being recognised, their history stays.
  ///
  /// There is no hard delete, deliberately. In v1 deleting a user also deleted
  /// every attendance row bearing their name. This removes their face rows -- the
  /// returned count says how many -- and sets the account inactive.
  ///
  /// Refused for your own account, and refused for an admin unless you are one.
  /// [reactivate] is the way back.
  Future<int> deactivate(int employeeId) async {
    final envelope = await _client.delete('/employees/$employeeId');
    return asInt(envelope.object['face_rows_removed']);
  }

  /// Bring a deactivated account back. Admin only.
  ///
  /// The person still has no enrolled face -- deactivation removed those rows --
  /// so [enrolFace] has to be run again before they can be recognised.
  Future<Employee> reactivate(int employeeId) async => Employee.fromJson(
    (await _client.post('/employees/$employeeId/reactivate')).object,
  );

  /// Enrol or replace this person's face from one frame. HR or admin.
  ///
  /// The frame must hold exactly one face: zero and two are both refused with 422,
  /// because guessing which of two faces to store is how the wrong person ends up
  /// recognised. Re-enrolling replaces the stored vector rather than adding
  /// another -- in v1 a second registration appended more vectors and the index
  /// averaged them, so every accidental repeat quietly degraded recognition.
  Future<FaceEnrolment> enrolFace(
    int employeeId, {
    String? filePath,
    List<int>? bytes,
  }) async {
    final envelope = await _client.postImage(
      '/employees/$employeeId/face',
      filePath: filePath,
      bytes: bytes,
      filename: 'enrol_$employeeId.jpg',
    );
    await evictFaceImage(employeeId);
    return FaceEnrolment.fromJson(envelope.object);
  }

  /// Forget the cached copy of somebody's face after it has been replaced.
  ///
  /// Flutter keys its image cache on the URL, and a person's face URL never
  /// changes -- it is `/employees/<id>/face` for the whole life of the account.
  /// So re-enrolling put new bytes on the server and every avatar in the app went
  /// on drawing the old ones until the process was killed: the enrolment looked
  /// like it had silently done nothing.
  ///
  /// Done here rather than at each call site because this is the only route that
  /// replaces the image, so this is the only place that can know the cache is
  /// stale. Both variants go: they are two addresses for one photograph and are
  /// cached separately.
  ///
  /// The station's copy of the same face is deliberately not evicted here --
  /// reaching it would mean importing the API facade this file is part of. A
  /// kiosk re-reads it on the next check anyway, and enrolment does not happen
  /// on a kiosk.
  Future<void> evictFaceImage(int employeeId) async {
    for (final variant in FaceVariant.values) {
      await NetworkImage(
        faceImageUrl(employeeId, variant: variant).toString(),
      ).evict();
    }
  }

  /// The enrolled photo as JPEG bytes. 404 when nobody enrolled one.
  ///
  /// Five real employees have embeddings but no stored image, which is why
  /// `employee_faces.image` is nullable and why this can legitimately 404 for
  /// someone who is nonetheless recognised.
  Future<Uint8List> faceImage(
    int employeeId, {
    FaceVariant variant = FaceVariant.normal,
  }) => _client.getImage(
    '/employees/$employeeId/face',
    query: {'variant': variant.wire},
  );

  /// The same image for a widget that fetches its own bytes. Pass
  /// [ApiClient.imageHeaders] with it -- the token is not accepted in the URL.
  Uri faceImageUrl(
    int employeeId, {
    FaceVariant variant = FaceVariant.normal,
  }) => _client.imageUrl('/employees/$employeeId/face', {
    'variant': variant.wire,
  });
}
