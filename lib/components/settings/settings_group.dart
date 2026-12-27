import 'package:material_ui/material_ui.dart';
import 'package:saber/components/settings/settings_subtitle.dart';

/// A heading above a rounded card of related settings.
class const SettingsGroup({
  super.key,
  final String? title,
  required final List<Widget> children,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            if (title != null) SettingsSubtitle(subtitle: title!),
            Padding(
              padding: const .symmetric(horizontal: 12, vertical: 8),
              child: Card(
                margin: .zero,
                elevation: 0,
                color: ColorScheme.of(context).surfaceContainer,
                clipBehavior: .antiAlias,
                shape: const RoundedRectangleBorder(
                  borderRadius: .all(.circular(20)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(children: children),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
