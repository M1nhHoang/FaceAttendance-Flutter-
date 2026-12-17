import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../config/app_platform.dart';
import '../config/app_version.dart';
import 'api_exception.dart';
import 'models/json_read.dart';
import 'session.dart';
import 'station_config.dart';

/// One decoded successful response.
///
/// The v2 envelope puts the payload under `data` and the paging counters beside
/// it -- `{"ok": true, "data": [...], "total": 42, "limit": 20, "offset": 0}` --
/// so a client that returned only `data` would throw away the counters and every
/// list screen would have to guess whether more rows exist. [meta] keeps them,
/// along with `range`, `device` and `message` where those appear.
class ApiEnvelope {
  final Object? data;
  final Map<String, dynamic> meta;
  final int statusCode;

  const ApiEnvelope({
    required this.data,
    required this.meta,
    required this.statusCode,
  });

  Map<String, dynamic> get object => asObject(data);

  List<Map<String, dynamic>> get list => asObjectList(data);
}

/// The transport for `/api/v1`.
///
/// Everything the server changed about how it answers is handled here once:
///
///   * every response is `{"ok": ...}`, so success is a field and not the status;
///   * a failure keeps its real HTTP status, which [ApiException] carries;
///   * the token goes in `Authorization: Bearer` and nowhere else;
///   * kiosk checks carry `X-Station-Key` and `X-Device-Code` instead of a login;
///   * every request says which version of the app sent it (`X-App-Version`),
///     and a 426 means the server no longer takes checks from this version;
///   * every request says which platform sent it (`X-App-Platform`), which with
///     the version tells the server whether a check must be attested; a 428
///     names why an unattested one was refused ([ApiException.attest]);
///   * images are endpoints with `image/jpeg`, not base64 inside JSON.
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  http.Client _http = http.Client();

  /// Swap the transport so the envelope, the error mapping and the UTF-8 decode
  /// can be exercised without a server. Not for app code.
  @visibleForTesting
  set httpClient(http.Client client) => _http = client;

  /// Plenty for a JSON round trip, short enough that a dead server is obvious.
  Duration timeout = const Duration(seconds: 15);

  /// Face detection, recognition and a liveness pass run inside the request, and
  /// a kiosk frame may hold several faces, each written in its own transaction.
  Duration uploadTimeout = const Duration(seconds: 45);

  /// Called when the server answers 401 on any route: the token expired, or the
  /// account was deactivated. Wire this to sign out and show the login screen --
  /// retrying cannot help, and every subsequent call would fail the same way.
  void Function()? onUnauthorized;

  /// Called when the server answers 426: this version of the app is older than
  /// the minimum the server takes checks from (`MIN_APP_VERSION`). Wire this to
  /// the dialog that leads to the store; like [onUnauthorized] it is one place,
  /// so neither check screen has to recognise the status itself.
  void Function()? onUpgradeRequired;

  String get baseUrl => AppConfig.apiBaseUrl;

  Uri uri(String path, [Map<String, dynamic>? query]) {
    final cleaned = <String, String>{};
    query?.forEach((key, value) {
      if (value == null) return;
      final text = value.toString();
      if (text.isEmpty) return;
      cleaned[key] = text;
    });
    return Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: cleaned.isEmpty ? null : cleaned);
  }

  // ---------------------------------------------------------------- requests

  /// A 401 on a station request is never a signed-out user.
  ///
  /// `require_station` answers 401 for exactly one thing: the `X-Station-Key`
  /// header does not match the server's shared secret. That is a fact about how
  /// the unit was provisioned, not about anybody's session -- and a kiosk has no
  /// session at all, because station mode is not reached by signing in.
  ///
  /// Routing it into `onUnauthorized` threw a wall-mounted terminal out to the
  /// login screen the instant somebody stood in front of it, which is both
  /// useless and hides the only message that could have got it fixed. Decided
  /// here rather than at each call site so no route has to remember.
  static bool _signalsSignOut({required bool station}) => !station;

  Future<ApiEnvelope> get(
    String path, {
    Map<String, dynamic>? query,
    bool station = false,
  }) => _send(
    () => _http
        .get(uri(path, query), headers: _headers(station: station))
        .timeout(timeout),
    signalUnauthorized: _signalsSignOut(station: station),
  );

  /// [wait] replaces [timeout] for a route that does slow work before it answers:
  /// the report exports build a workbook and hand it to a mail server, which may
  /// take its own 30 seconds (`services/mailer.py`).
  Future<ApiEnvelope> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    bool station = false,
    bool signalUnauthorized = true,
    Duration? wait,
  }) => _send(
    () => _http
        .post(
          uri(path, query),
          headers: _headers(station: station, json: true),
          body: jsonEncode(body ?? const {}),
        )
        .timeout(wait ?? timeout),
    signalUnauthorized:
        signalUnauthorized && _signalsSignOut(station: station),
  );

  /// Post [fields] as an ordinary form (`application/x-www-form-urlencoded`):
  /// the kiosk's attestation session, whose values are form fields like a
  /// check's and carry no image.
  Future<ApiEnvelope> postForm(
    String path, {
    required Map<String, String> fields,
    bool station = false,
    bool signalUnauthorized = true,
  }) => _send(
    () => _http
        .post(uri(path), headers: _headers(station: station), body: fields)
        .timeout(timeout),
    signalUnauthorized:
        signalUnauthorized && _signalsSignOut(station: station),
  );

  Future<ApiEnvelope> patch(String path, {Map<String, dynamic>? body}) => _send(
    () => _http
        .patch(
          uri(path),
          headers: _headers(json: true),
          body: jsonEncode(body ?? const {}),
        )
        .timeout(timeout),
  );

  Future<ApiEnvelope> delete(String path, {Map<String, dynamic>? query}) =>
      _send(
        () => _http
            .delete(uri(path, query), headers: _headers())
            .timeout(timeout),
      );

  /// Upload one image as `multipart/form-data`.
  ///
  /// Every route that looks at a face takes the frame this way under the field
  /// name `image`, with any extra values -- `lat`, `lng` -- as sibling fields.
  /// Give either [filePath] (a camera capture on disk) or [bytes] (a frame
  /// already in memory). [headers] go on top of the usual ones: a kiosk's
  /// attestation session (`X-Station-Session`).
  Future<ApiEnvelope> postImage(
    String path, {
    String? filePath,
    List<int>? bytes,
    String filename = 'frame.jpg',
    Map<String, String>? fields,
    Map<String, String>? headers,
    bool station = false,
  }) async {
    if (filePath == null && bytes == null) {
      throw ArgumentError('postImage needs either filePath or bytes');
    }
    final request = http.MultipartRequest('POST', uri(path))
      ..headers.addAll(_headers(station: station))
      ..headers.addAll(headers ?? const {})
      ..fields.addAll(fields ?? const {});

    request.files.add(
      filePath != null
          ? await http.MultipartFile.fromPath(
              'image',
              filePath,
              filename: filename,
            )
          : http.MultipartFile.fromBytes('image', bytes!, filename: filename),
    );

    return _send(
      () async {
        // Through the shared client like every other request, not
        // `request.send()`, which opens a client of its own: one transport for
        // everything, and one a test can stand in for.
        final streamed = await _http.send(request).timeout(uploadTimeout);
        return http.Response.fromStream(streamed);
      },
      signalUnauthorized: _signalsSignOut(station: station),
    );
  }

  /// Fetch an image endpoint's bytes.
  ///
  /// `GET /checks/<id>/photo` and `GET /employees/<id>/face` answer with
  /// `image/jpeg`, so there is no envelope to decode -- but they are authenticated
  /// like everything else, and a 404 there is a normal "no photo was captured".
  ///
  /// [station] carries the same meaning as everywhere else, and is honoured here
  /// for the same reason: every other verb routes its 401 through
  /// [_signalsSignOut], and this one hand-rolls its response handling rather
  /// than going through `_decode`. Today no station route is fetched this way --
  /// the kiosk's portraits go through [imageUrl] plus [imageHeaders] -- so this
  /// is closing the gap before somebody falls into it, not fixing a live fault.
  Future<Uint8List> getImage(
    String path, {
    Map<String, dynamic>? query,
    bool station = false,
  }) async {
    try {
      final response = await _http
          .get(uri(path, query), headers: _headers(station: station))
          .timeout(timeout);

      if (response.statusCode == 200) return response.bodyBytes;
      if (response.statusCode == 401 && _signalsSignOut(station: station)) {
        onUnauthorized?.call();
      }
      if (response.statusCode == 426) onUpgradeRequired?.call();
      throw ApiException(
        _errorFromBody(response) ?? 'could not load image',
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException.network(_describeTransportFailure(error));
    }
  }

  /// Headers for `Image.network` or `CachedNetworkImage`, so a widget can point
  /// straight at [imageUrl] instead of buffering the bytes through Dart. The URL
  /// alone is not enough: the token is not accepted in the query string.
  ///
  /// Both credentials, when both exist. A kiosk has no session at all, so an
  /// image widget on that screen would otherwise send nothing and be refused;
  /// the station headers are ignored by every route that does not ask for them.
  Map<String, String> get imageHeaders => {
    ..._appHeaders,
    ...Session.instance.authHeaders,
    ...StationConfig.instance.headers,
  };

  Uri imageUrl(String path, [Map<String, dynamic>? query]) => uri(path, query);

  /// `GET /` -- liveness only, and outside `/api/v1`. Deliberately touches
  /// nothing on the server, so it says "reachable", not "ready".
  Future<bool> ping() async {
    try {
      final response = await _http
          .get(Uri.parse('${AppConfig.apiRoot}/'), headers: _appHeaders)
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ----------------------------------------------------------------- plumbing

  Map<String, String> _headers({bool station = false, bool json = false}) => {
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
    ..._appHeaders,
    ...Session.instance.authHeaders,
    if (station) ...StationConfig.instance.headers,
  };

  /// `X-App-Version: 1.0.6` and `X-App-Platform: android`, on every request,
  /// the multipart check uploads included.
  ///
  /// The version: the server refuses a check from a version below its minimum
  /// (426), and an app that says nothing counts as below it. Left out only when
  /// the platform could not say which version this is (see [AppVersion.load]).
  ///
  /// The platform: from 1.0.6 on, a check from a platform the server verifies
  /// must carry an attestation of that platform's kind. Left out on a build
  /// that is neither Android nor iOS ([AppPlatform.wire]).
  static Map<String, String> get _appHeaders {
    final version = AppVersion.name;
    final platform = AppPlatform.wire;
    return {
      'X-App-Version': ?version,
      'X-App-Platform': ?platform,
    };
  }

  Future<ApiEnvelope> _send(
    Future<http.Response> Function() request, {
    bool signalUnauthorized = true,
  }) async {
    final http.Response response;
    try {
      response = await request();
    } catch (error) {
      throw ApiException.network(_describeTransportFailure(error));
    }
    return _decode(response, signalUnauthorized: signalUnauthorized);
  }

  ApiEnvelope _decode(
    http.Response response, {
    bool signalUnauthorized = true,
  }) {
    // Decode as UTF-8 explicitly. `response.body` follows the charset in the
    // Content-Type header and falls back to latin-1, which mangles every
    // Vietnamese name the server sends.
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);

    Map<String, dynamic>? payload;
    if (text.isNotEmpty) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map<String, dynamic>) payload = decoded;
      } on FormatException {
        // Left null: handled below as a non-JSON answer, which means something
        // other than this API replied -- a proxy error page, or the wrong host.
      }
    }

    if (payload == null) {
      throw ApiException(
        'unexpected response from the server${_snippet(text)}',
        statusCode: response.statusCode,
      );
    }

    if (payload['ok'] == true) {
      final meta = Map<String, dynamic>.from(payload)
        ..remove('ok')
        ..remove('data');
      return ApiEnvelope(
        data: payload['data'],
        meta: meta,
        statusCode: response.statusCode,
      );
    }

    // `ok: false` -- or a status that says failure while the body says nothing
    // useful. Either way the status is the server's, not one invented here.
    //
    // Not every 401 is an expired session: a wrong password is one too, and
    // treating it as one would reset the login screen the user is typing into.
    // Sign-in opts out; everything else opts in, because for an authenticated
    // route a 401 means exactly one thing.
    if (response.statusCode == 401 && signalUnauthorized) {
      onUnauthorized?.call();
    }
    // Only the two check routes answer 426 today, but whichever route it is,
    // the answer is the same: this version is too old to go on with.
    if (response.statusCode == 426) onUpgradeRequired?.call();
    throw ApiException(
      asStringOrNull(payload['error']) ?? 'request failed',
      statusCode: response.statusCode,
      attest: asStringOrNull(payload['attest']),
    );
  }

  String? _errorFromBody(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) return asStringOrNull(decoded['error']);
    } catch (_) {
      // An image route answering with something unparseable has nothing to add.
    }
    return null;
  }

  String _snippet(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    return ': ${trimmed.substring(0, trimmed.length > 120 ? 120 : trimmed.length)}';
  }

  /// Say which failure it was. "Network error" for all three is what made the v1
  /// screens indistinguishable when the server had simply moved.
  String _describeTransportFailure(Object error) {
    if (error is TimeoutException) {
      return 'the server did not answer in time';
    }
    if (error is SocketException) {
      return 'cannot reach the server at ${AppConfig.serverUrl}';
    }
    if (error is http.ClientException) {
      return 'the connection was interrupted: ${error.message}';
    }
    if (error is HandshakeException) {
      return 'the secure connection to the server was refused';
    }
    return error.toString();
  }
}
