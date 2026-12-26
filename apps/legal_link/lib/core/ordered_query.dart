import 'package:supabase_flutter/supabase_flutter.dart';

extension OrderedQuery<T> on PostgrestFilterBuilder<T> {
  /// Orders by PostgREST [terms], e.g. `created_at.desc,id.desc`.
  ///
  /// Use instead of `.order()`, which always appends `.nullslast`. PostgREST
  /// 17.2 renders that as invalid SQL ("NULLS LASTLIMIT", 42601) whenever a
  /// limit applies, and the server's `max_rows` applies one to every query.
  ///
  /// Without the suffix, `desc` puts nulls first and `asc` puts them last.
  PostgrestFilterBuilder<T> orderBy(String terms) {
    final dot = terms.indexOf('.');
    return filter('order', terms.substring(0, dot), terms.substring(dot + 1));
  }
}
