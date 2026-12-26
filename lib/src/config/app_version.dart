/// Versão instalada do app. O script `tool/sync_version.py` atualiza este
/// arquivo junto com o `pubspec.yaml` a partir dos commits.
const appVersion = '1.3.0';

const githubRepo = 'itsrafaangelo/Minitela-Positivo-Vision-R15M';

const githubReleasesUrl =
    'https://github.com/itsrafaangelo/Minitela-Positivo-Vision-R15M/releases';

String githubReleaseTagUrl(String tag) =>
    'https://github.com/itsrafaangelo/Minitela-Positivo-Vision-R15M/releases/tag/$tag';
