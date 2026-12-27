import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The LibreOffice version in the Android app,
/// see android/app/build.gradle.kts.
const _libreOfficeTag = 'libreoffice-26.8.4.1';

const _about =
    'On Android, Word files are converted by LibreOffice, which is licensed '
    'under the Mozilla Public License 2.0.\n'
    '\n'
    'Source code: '
    'https://github.com/LibreOffice/core/tree/$_libreOfficeTag\n'
    '\n'
    'The libraries and fonts are taken unmodified from the LibreOffice Viewer '
    'build published by F-Droid (org.documentfoundation.libreoffice).\n'
    '\n'
    'This includes the OpenSymbol font (opens___.ttf), licensed under the '
    'Mozilla Public License 2.0, (c) 2009 Sun Microsystems Inc. and '
    'LibreOffice contributors.';

/// Adds LibreOffice and its third-party notices to the app's licence page.
Stream<LicenseEntry> libreOfficeLicenses() async* {
  const packages = ['LibreOffice'];
  yield const LicenseEntryWithLineBreaks(packages, _about);
  for (final name in const ['NOTICE', 'MPL-2.0', 'THIRD_PARTY']) {
    final text = await rootBundle.loadString(
      'assets/licenses/libreoffice/$name.txt',
    );
    yield LicenseEntryWithLineBreaks(packages, text);
  }
}
