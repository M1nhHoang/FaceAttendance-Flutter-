import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/endpoints/attendance_endpoints.dart';
import 'package:flutter_application_1/api/models/enums.dart';
import 'package:flutter_application_1/services/attestation/client_data.dart';

/// The test vectors of the server <-> app attestation contract (`vectors.json`
/// beside CONTRACT.md, v1 2026-12-16), copied here value for value. The
/// server's tests reproduce the same ones: an attestation made over anything
/// else than these bytes is refused there.

/// bytes(range(256)) repeated 4 times: 1024 bytes.
final List<int> _image = [
  for (var i = 0; i < 4; i++)
    for (var b = 0; b < 256; b++) b,
];

const _imageSha256 =
    '785b0751fc2c53dc14a4ce3d800e69ef9ce1009eb327ccf458afe09c242c26c9';

const _phoneWithFix =
    'fa-check-v1\nch-123\n'
    '785b0751fc2c53dc14a4ce3d800e69ef9ce1009eb327ccf458afe09c242c26c9\n'
    '16.054322\n108.202381\n12.5\n3\nfalse\n';
const _phoneWithFixHash =
    'ee83d8ee2ec07425961cb57d17434204b2f9e98a7943c19d1497a6f1650aee97';

const _phoneWithoutFix =
    'fa-check-v1\nch-123\n'
    '785b0751fc2c53dc14a4ce3d800e69ef9ce1009eb327ccf458afe09c242c26c9\n'
    '\n\n\n\n\nno_fix';
const _phoneWithoutFixHash =
    '171994c35fef29f006bb41ce32be369247dd78fec8dbe66718c20f0449ddefdd';

const _station = 'fa-station-v1\nch-456\nSTATION-01';
const _stationHash =
    'fb642693a17751a942b826b9544e741411c9d0fc3a3c6359d5c1e9279a03af2b';

const _keyChallenge = 'ch-789';
const _keyHash =
    'dce62c19ce2b87cdd33254011d0b64d14700dce38dbc3fa9e324d10e74434967';

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('the image is 1024 bytes and hashes to the vector', () {
    expect(_image, hasLength(1024));
    expect(sha256Hex(_image), _imageSha256);
  });

  group('a phone check with a fix', () {
    // Made the way the check screen makes them, from the fix's own numbers.
    final fields = AttendanceEndpoints.locationFields(
      16.054322,
      108.202381,
      accuracy: 12.5,
      age: const Duration(seconds: 3),
      mocked: false,
    );

    test('the fields are the strings the vector was made of', () {
      expect(fields, {
        'lat': '16.054322',
        'lng': '108.202381',
        'accuracy': '12.5',
        'location_age': '3',
        'mocked': 'false',
      });
    });

    test('the client data is the vector, byte for byte', () {
      expect(
        phoneClientData(
          challenge: 'ch-123',
          imageSha256Hex: sha256Hex(_image),
          fields: fields,
        ),
        _phoneWithFix,
      );
    });

    test('the request hash is the vector, and the assertion hash the same bytes', () {
      expect(integrityRequestHash(_phoneWithFix), _phoneWithFixHash);
      expect(integrityRequestHash(_phoneWithFix), hasLength(64));
      expect(_hex(assertionClientDataHash(_phoneWithFix)), _phoneWithFixHash);
      expect(assertionClientDataHash(_phoneWithFix), hasLength(32));
    });
  });

  group('a phone check without a fix', () {
    final fields = AttendanceEndpoints.locationFields(
      null,
      null,
      missing: LocationMissing.noFix,
    );

    test('only the reason is sent, and every other line is empty', () {
      expect(fields, {'location_missing': 'no_fix'});
      expect(
        phoneClientData(
          challenge: 'ch-123',
          imageSha256Hex: _imageSha256,
          fields: fields,
        ),
        _phoneWithoutFix,
      );
    });

    test('the request hash is the vector', () {
      expect(integrityRequestHash(_phoneWithoutFix), _phoneWithoutFixHash);
    });
  });

  test('a kiosk session: the client data and its hash are the vector', () {
    final data = stationClientData(challenge: 'ch-456', deviceCode: 'STATION-01');
    expect(data, _station);
    expect(integrityRequestHash(data), _stationHash);
    expect(_hex(assertionClientDataHash(data)), _stationHash);
  });

  test('an iOS key is attested over the hash of the challenge alone', () {
    expect(_hex(keyAttestationHash(_keyChallenge)), _keyHash);
    expect(keyAttestationHash(_keyChallenge), hasLength(32));
  });

  test('no line is added at the end, and a missing field is an empty line', () {
    final data = phoneClientData(
      challenge: 'c',
      imageSha256Hex: 'h',
      fields: const {'mocked': 'true'},
    );
    expect(data, 'fa-check-v1\nc\nh\n\n\n\n\ntrue\n');
    expect(data.split('\n'), hasLength(9));
  });
}
