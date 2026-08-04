import 'json_read.dart';

/// A list response with its paging counters.
///
/// The v2 envelope carries `total`, `limit` and `offset` as siblings of `data`,
/// not inside it, and the count is offset/limit rather than v1's page number. So
/// this holds what the server actually said instead of a page index the client
/// would have to keep in step by itself.
class Paged<T> {
  final List<T> items;

  /// Rows matching the query, before [limit] was applied.
  final int total;

  final int limit;
  final int offset;

  const Paged({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  factory Paged.fromEnvelope(
    List<T> items,
    Map<String, dynamic> meta,
  ) =>
      Paged(
        items: items,
        total: asInt(meta['total'], fallback: items.length),
        limit: asInt(meta['limit'], fallback: items.length),
        offset: asInt(meta['offset']),
      );

  /// Rows exist past this page. The offset for the next request is [nextOffset].
  bool get hasMore => offset + items.length < total;

  int get nextOffset => offset + (limit > 0 ? limit : items.length);

  bool get isEmpty => items.isEmpty;

  Paged<T> followedBy(Paged<T> next) => Paged(
        items: [...items, ...next.items],
        total: next.total,
        limit: next.limit,
        offset: offset,
      );
}
