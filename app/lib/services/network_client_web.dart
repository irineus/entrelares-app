import 'package:http/http.dart' as http;

import 'read_resilient_client.dart';

/// Web half: the browser's own client, which bounds a dead connect by itself —
/// but not a connection that went silent after the request, so READS get the
/// same deadline and retry as native (T-113).
http.Client createNetworkClient() => ReadResilientClient(http.Client());
