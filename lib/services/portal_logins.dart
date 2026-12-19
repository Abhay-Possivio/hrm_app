// When the server creates employee portal logins (employee add / edit / bulk sheet), its answer carries
// each new login's random first password (`portal_login`, or `portal_logins` for many). It is shown once.
// The app (router.dart) sets [onPortalLoginAnswer] to show them; the services only pass the answer on.

/// Set by the app to show the first passwords in the answer (if any).
void Function(Object? answer)? onPortalLoginAnswer;

/// Called by the services with every answer that may hold new portal logins.
void announcePortalLogins(Object? answer) => onPortalLoginAnswer?.call(answer);
