import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/home_side_menu.dart';
import 'package:saber/components/navbar/bottom_navbar.dart';
import 'package:saber/components/navbar/top_adwaita_navbar.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/pages/home/home.dart';
import 'package:stow_codecs/stow_codecs.dart';

class ResponsiveNavbar extends HookWidget {
  const new({
    super.key,
    required this.body,
    this.selectedIndex = 0,
    this.menuItem = .recent,
  });

  final Widget body;
  final int selectedIndex;
  final HomeMenuItem menuItem;

  static var isLargeScreen = true;

  void onDestinationSelected(BuildContext context, int index) {
    // favourites share the index of the browse page, which can be left for it
    if (index == selectedIndex && menuItem != .favourites) return;
    goToHomeMenuItem(
      context,
      menuItem,
      HomeMenuItem.of(HomePage.subpages[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    useListenable(stows.locale); // update navbar text

    final theme = Theme.of(context);

    final screenSize = MediaQuery.sizeOf(context);
    isLargeScreen = useListenableSelector(
      stows.layoutSize,
      () => switch (stows.layoutSize.value) {
        .auto => screenSize.width >= 600,
        .phone => false,
        .tablet => true,
      },
    );

    if (isLargeScreen) {
      final content = Row(
        crossAxisAlignment: .stretch,
        children: [
          SizedBox(
            width: HomeSideMenu.width,
            child: HomeSideMenu(
              selected: menuItem,
              onSelected: (item) => goToHomeMenuItem(context, menuItem, item),
            ),
          ),
          Expanded(child: body),
        ],
      );
      return Scaffold(
        appBar: theme.platform == .linux
            ? TopAdwaitaNavbar(
                selectedIndex: selectedIndex,
                onDestinationSelected: (i) => onDestinationSelected(context, i),
              )
            : null,
        body: content,
      );
    }

    final navbarClearance = BottomNavbar.clearanceHeightOf(context);
    final mediaQuery = MediaQuery.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Stack(
        children: [
          MediaQuery(
            data: mediaQuery.copyWith(
              padding: mediaQuery.padding + .only(bottom: navbarClearance),
              viewPadding:
                  mediaQuery.viewPadding + .only(bottom: navbarClearance),
            ),
            child: body,
          ),
          PositionedDirectional(
            bottom: 0,
            end: 0,
            child: BottomNavbar(
              selectedIndex: selectedIndex,
              onDestinationSelected: (i) => onDestinationSelected(context, i),
            ),
          ),
        ],
      ),
    );
  }
}

enum LayoutSize {
  auto,
  phone,
  tablet;

  static const codec = EnumCodec(values);
}
