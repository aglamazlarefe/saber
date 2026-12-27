import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:stow_codecs/stow_codecs.dart';

/// Switches between the shelf and the list.
class const HomeLayoutButton({super.key}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    final isList = useValueListenable(stows.homeLayout) == .list;
    return IconButton(
      tooltip: isList ? t.home.library.shelfView : t.home.library.listView,
      onPressed: () => stows.homeLayout.value = isList ? .shelf : .list,
      icon: Icon(isList ? Icons.grid_view : Icons.view_list),
    );
  }
}

/// The masonry and simple grids are only kept so that old preferences still
/// decode; they're shown as the shelf.
enum HomeLayout {
  masonryGrid,
  simpleGrid,
  shelf,
  list;

  static const codec = EnumCodec(values);
}
