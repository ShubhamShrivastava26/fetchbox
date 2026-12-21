/// Streaming JSON index and tree model for very large responses.
///
/// Instead of `jsonDecode` (millions of Dart objects), one pass over the raw
/// UTF-8 bytes fills flat typed arrays. Rows decode only their own slice.
library;

export 'src/json_index.dart';
export 'src/json_search.dart';
export 'src/json_tree.dart';
export 'src/text_lines.dart';
