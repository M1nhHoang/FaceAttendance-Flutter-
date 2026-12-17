/// Reads back what `http.MultipartRequest` sent, as `MockClient` hands it to a
/// test: the text fields by name, and the bytes of a file part.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

/// The parts of [request], each as (headers, body) in latin-1, which keeps
/// every byte as one character so a file part can be read back exactly.
List<(String, String)> _parts(http.Request request) {
  final type = request.headers['content-type'] ?? '';
  final boundary = RegExp(r'boundary=(.+)$').firstMatch(type)?.group(1);
  if (boundary == null) return const [];
  final body = latin1.decode(request.bodyBytes);
  final parts = <(String, String)>[];
  for (final chunk in body.split('--$boundary')) {
    final split = chunk.indexOf('\r\n\r\n');
    if (split < 0) continue;
    var value = chunk.substring(split + 4);
    if (value.endsWith('\r\n')) value = value.substring(0, value.length - 2);
    parts.add((chunk.substring(0, split), value));
  }
  return parts;
}

/// The text fields of a multipart [request], by name.
Map<String, String> multipartFields(http.Request request) => {
  for (final (headers, value) in _parts(request))
    if (!headers.contains('filename='))
      RegExp(r'name="([^"]*)"').firstMatch(headers)!.group(1)!: utf8.decode(
        latin1.encode(value),
      ),
};

/// The bytes of the file part named [name], or null.
List<int>? multipartFile(http.Request request, String name) {
  for (final (headers, value) in _parts(request)) {
    if (headers.contains('name="$name"') && headers.contains('filename=')) {
      return latin1.encode(value);
    }
  }
  return null;
}
