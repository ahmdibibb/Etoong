import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/app_error_message.dart';

class DeviceSessionHttpClient extends http.BaseClient {
  DeviceSessionHttpClient(this._inner, {required this.onRevokedSession});

  final http.Client _inner;
  final FutureOr<void> Function(String accessToken) onRevokedSession;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final auth = request.headers['authorization'];
    final response = await _inner.send(request);
    if (auth == null ||
        !auth.startsWith('Bearer ') ||
        (response.statusCode != 401 && response.statusCode != 403)) {
      return response;
    }
    final bytes = await response.stream.toBytes();
    Object? body;
    try {
      body = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      // SDK tetap menerima respons asli, termasuk galat non-JSON.
    }
    if (body case {
      'code': final String code,
      'message': final String message,
    } when isRevokedDeviceSession(code, message)) {
      await onRevokedSession(auth.substring('Bearer '.length));
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}
