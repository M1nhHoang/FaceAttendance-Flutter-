/// The exact bytes an attestation is bound to: the "client data" of the
/// server <-> app contract (section 3).
///
/// A token or an assertion proves only what it was made over. Making it over a
/// hash of the photo, the location fields and a one-time challenge is what stops
/// a valid token from being lifted off one check and put on another: the server
/// rebuilds the same text from what it received and compares hashes. So the
/// text has to be rebuilt to the byte: lines joined by "\n", no trailing "\n",
/// UTF-8, and every value exactly as it went into the multipart form ("12.5",
/// not 12.5 printed again). A field that was not sent is an empty line.
///
/// `test/attestation_vectors_test.dart` reproduces the contract's vectors; the
/// server's tests reproduce the same ones.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The first line of a phone check's client data.
const String phoneClientDataTag = 'fa-check-v1';

/// The first line of a kiosk session's client data.
const String stationClientDataTag = 'fa-station-v1';

/// The location fields, in the order their lines follow the photo's hash.
const List<String> phoneClientDataFields = [
  'lat',
  'lng',
  'accuracy',
  'location_age',
  'mocked',
  'location_missing',
];

/// Lowercase hex SHA-256 of [bytes]: 64 characters.
String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// SHA-256 of [bytes], the 32 raw bytes.
Uint8List sha256Bytes(List<int> bytes) =>
    Uint8List.fromList(sha256.convert(bytes).bytes);

/// A phone check's client data: the tag, the [challenge], the hex SHA-256 of
/// the photo as uploaded ([imageSha256Hex]), then one line for each of
/// [phoneClientDataFields] with its value in [fields], or empty.
String phoneClientData({
  required String challenge,
  required String imageSha256Hex,
  required Map<String, String> fields,
}) => [
  phoneClientDataTag,
  challenge,
  imageSha256Hex,
  for (final name in phoneClientDataFields) fields[name] ?? '',
].join('\n');

/// A kiosk session's client data: the tag, the [challenge], and the device code
/// exactly as it goes out in `X-Device-Code`.
String stationClientData({
  required String challenge,
  required String deviceCode,
}) => [stationClientDataTag, challenge, deviceCode].join('\n');

/// What a Play Integrity standard request is bound to: the lowercase hex
/// SHA-256 of the client data's UTF-8 bytes (64 characters, within the API's
/// limit of 500).
String integrityRequestHash(String clientData) =>
    sha256Hex(utf8.encode(clientData));

/// What an App Attest assertion is made over: the SHA-256 of the client data's
/// UTF-8 bytes, as 32 raw bytes.
Uint8List assertionClientDataHash(String clientData) =>
    sha256Bytes(utf8.encode(clientData));

/// What an App Attest key is attested over when it is registered: the SHA-256
/// of the challenge's UTF-8 bytes.
Uint8List keyAttestationHash(String challenge) =>
    sha256Bytes(utf8.encode(challenge));
