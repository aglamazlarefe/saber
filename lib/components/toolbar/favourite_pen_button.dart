import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/uni_icon.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/tools/favourite_pen.dart';
import 'package:saber/i18n/strings.g.dart';

/// A favourite pen in the toolbar. A long press removes it.
class FavouritePenButton extends StatelessWidget {
  const new({
    super.key,
    required this.favourite,
    required this.selected,
    required this.invert,
    required this.onPressed,
    required this.onRemove,
  });

  final FavouritePen favourite;
  final bool selected;
  final bool invert;
  final VoidCallback onPressed;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final pen = favourite.pen;
    return Tooltip(
      message: t.editor.penOptions.favourite(
        pen: pen.name,
        size: favourite.size.round(),
      ),
      // a long press removes the pen instead
      triggerMode: .manual,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkResponse(
          onTap: onPressed,
          onLongPress: onRemove,
          radius: 20,
          child: Container(
            width: 40,
            height: 40,
            alignment: .center,
            decoration: BoxDecoration(
              shape: .circle,
              color: invert ? Colors.black : Colors.white,
              border: Border.all(
                color: selected ? colorScheme.primary : colorScheme.outline,
                width: selected ? 3 : 1,
              ),
            ),
            child: UniIcon(
              pen.icon,
              size: 16,
              color: favourite.color.withInversion(invert),
            ),
          ),
        ),
      ),
    );
  }
}
