import 'dart:convert';

enum PasskeyProblem {
  /// The person closed the prompt, or it timed out.
  cancelled,

  /// This phone already holds a passkey for the account.
  exists,
  failed,
}

/// What the browser's fingerprint / Face ID prompt gave back: a credential to
/// send to the server, or why there is none.
class PasskeyReply {
  const PasskeyReply.ok(Map<String, dynamic> this.credential) : problem = null;
  const PasskeyReply.problem(PasskeyProblem this.problem) : credential = null;

  final Map<String, dynamic>? credential;
  final PasskeyProblem? problem;

  /// Reads web/pwa.js's answer: `{"ok": …}` or `{"error": "…"}`.
  static PasskeyReply parse(String text) {
    try {
      final data = jsonDecode(text) as Map<String, dynamic>;
      final ok = data['ok'];
      if (ok is Map) return PasskeyReply.ok(Map<String, dynamic>.from(ok));
      return PasskeyReply.problem(switch (data['error']) {
        'cancelled' => PasskeyProblem.cancelled,
        'exists' => PasskeyProblem.exists,
        _ => PasskeyProblem.failed,
      });
    } catch (_) {
      return const PasskeyReply.problem(PasskeyProblem.failed);
    }
  }
}
