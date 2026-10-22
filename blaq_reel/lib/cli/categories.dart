// The headings `blaq_reel --help` groups its commands under, so a film's
// commands (`.reel`, the Mac path) stand apart from the older JSON reels'.
// The help sorts them by name, which puts films first and the older reels
// near the end.

/// Setting an app up.
const setUpCategory = 'Set up';

/// A film: a `.reel` scene script, rendered by the app's Mac build.
const filmCategory =
    'Films: .reel scene scripts, on the Mac (render and stills also take a '
    'JSON reel by name)';

/// Sounds and voices, for either kind.
const soundCategory = 'Sound and voice';

/// The older JSON and Dart reels, rendered inside `flutter test`.
const jsonCategory = 'The older JSON reels (flutter test, a 2D phone)';

/// Tidying up.
const tidyCategory = 'Tidying up';
