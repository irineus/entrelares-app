/// T-113 — how long a READ may wait for its answer, and the one retry it gets.
///
/// T-18 bounded only the CONNECT (8 s, native): a request that reached a
/// connection which then went silent waited for the operating system, minutes
/// on Android. Measured on the owner's phone (03/12/2026, 5G, first opening
/// after a Play update): Despesas sat on its skeleton and never answered,
/// because nothing ever failed — and a screen with no failure has nothing to
/// retry. The second shape is the pooled connection the mobile network dropped
/// while the app was idle: the first read after a pause fails at once with
/// "Connection closed before full header was received" or a reset, and a fresh
/// connection would have answered.
///
/// Only idempotent reads are touched. A write that timed out may still have
/// been applied by the server, and repeating it is the server's question to
/// answer with an idempotency key, never the transport's to guess — writes
/// keep T-18's behaviour exactly.
library;

/// How long a read may wait for the response HEADERS once the request is on
/// the wire. The body is not timed: a big month streams as slowly as it
/// needs. Twenty seconds is several times the slowest healthy read measured
/// in production (a cold database answering the first query of the day), and
/// short enough that a dead connection becomes a failure the screen can show
/// and retry while the reader is still looking.
const readResponseTimeout = Duration(seconds: 20);

/// The pause before the one retry — long enough for the connection pool to
/// drop the dead socket, short enough to stay under a skeleton's patience.
const readRetryDelay = Duration(milliseconds: 300);

/// GET and HEAD: the requests that change nothing on the server.
bool isIdempotentRead(String method) {
  final m = method.toUpperCase();
  return m == 'GET' || m == 'HEAD';
}

/// The failures that say "this connection died", not "there is no network":
/// a pooled socket the carrier dropped while the app was idle. A refused
/// connect, a failed lookup or an unreachable network is the reader being
/// offline, and retrying would only delay the strip that tells them so. A
/// timeout is not retried either — it already spent [readResponseTimeout].
bool isDroppedConnection(String raw) {
  if (raw.contains('TimeoutException')) return false;
  return raw.contains('Connection closed') ||
      raw.contains('Connection reset') ||
      raw.contains('Broken pipe') ||
      raw.contains('connection abort');
}

/// Whether a read that failed with [error] on attempt number [attempt]
/// (0 = the first) is sent once more.
bool shouldRetryRead(
        {required String method, required int attempt, required String error}) =>
    attempt == 0 && isIdempotentRead(method) && isDroppedConnection(error);
