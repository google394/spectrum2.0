import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const base = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:3000');

class ApiError implements Exception {
  ApiError(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

String cookie = '';

Future<void> restore() async => cookie = (await SharedPreferences.getInstance()).getString('sid') ?? '';

Future<dynamic> api(String path, [String method = 'GET', Map<String, dynamic>? body]) async {
  final req = http.Request(method, Uri.parse('$base/api$path'))
    ..headers.addAll({'Content-Type': 'application/json', 'Cookie': cookie});
  if (method != 'GET') req.body = jsonEncode(body ?? {});
  final res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 90)));
  final set = res.headers['set-cookie'];
  if (set != null) {
    cookie = set.split(';').first;
    (await SharedPreferences.getInstance()).setString('sid', cookie);
  }
  final data = jsonDecode(res.body);
  if (res.statusCode >= 400) throw ApiError(res.statusCode, data['error']);
  return data;
}
