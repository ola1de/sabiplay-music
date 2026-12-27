/// Google Sign-In configuration.
///
/// [googleServerClientId] is the *Web application* OAuth client ID from
/// Google Cloud project `sabiplay-music`. It is a public identifier (not a
/// secret) and is required on Android by google_sign_in 7.x — without it
/// sign-in fails with `serverClientId must be provided on Android`.
/// The matching Android OAuth client (package ng.olawande.sabiplay +
/// release SHA-1) authorizes the app itself.
const String googleServerClientId =
    '270978929841-6fgnsvstlqn9l24dp6i7md8qnpa7b4j7.apps.googleusercontent.com';

/// True once a real Web OAuth client ID has been embedded.
bool get googleSignInConfigured =>
    googleServerClientId.endsWith('.apps.googleusercontent.com');

/// Maps any sign-in failure to a short, friendly message.
/// Raw exception text must never reach the UI.
String friendlyGoogleSignInError(Object? error) {
  final msg = '${error ?? ''}'.toLowerCase();
  if (msg.contains('canceled') ||
      msg.contains('cancelled') ||
      msg.contains('sign_in_canceled')) {
    return 'Sign-in cancelled';
  }
  if (msg.contains('clientconfigurationerror') ||
      msg.contains('serverclientid') ||
      msg.contains('providerconfigurationerror') ||
      msg.contains('developer_error') ||
      msg.contains('10:')) {
    return "Google sign-in isn't set up correctly in this build yet. "
        'Guest mode still works fully.';
  }
  if (msg.contains('network') ||
      msg.contains('socket') ||
      msg.contains('timeout')) {
    return "Couldn't reach Google. Check your connection and try again.";
  }
  if (msg.contains('interrupted') || msg.contains('uiunavailable')) {
    return 'Sign-in was interrupted. Please try again.';
  }
  return "Couldn't sign in with Google. Please try again — "
      'guest mode still works fully.';
}
