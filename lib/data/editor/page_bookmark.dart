import 'package:flutter/foundation.dart';

/// Marks the page it belongs to. The [name] is optional, so it can be empty.
@immutable
class PageBookmark {
  const new([this.name = '']);

  final String name;

  Map<String, dynamic> toJson() => {if (name.isNotEmpty) 'n': name};

  /// Returns null if [json] isn't a bookmark.
  static PageBookmark? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['n'];
    return PageBookmark(name is String ? name : '');
  }

  @override
  bool operator ==(Object other) => other is PageBookmark && other.name == name;

  @override
  int get hashCode => name.hashCode;
}
