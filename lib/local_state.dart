import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// iOS 令牌放 Keychain；业务草稿保留在本机私有目录并按服务器和账号隔离。
class LocalState {
  static const native = MethodChannel('sps/native');
  static final Future<String> applicationVersion = _readApplicationVersion();
  static Future<String> _readApplicationVersion() async {
    try {
      final value = await native.invokeMapMethod<String, dynamic>('appVersion');
      final version = value?['version']?.toString() ?? '';
      final build = value?['build']?.toString() ?? '';
      return version.isEmpty ? 'Orbis' : 'Orbis $version ($build)';
    } catch (_) {
      return 'Orbis';
    }
  }

  static Future<File> file(String name) async =>
      File('${(await getApplicationSupportDirectory()).path}/$name');

  static Future<Map<String, dynamic>> readSession() async {
    final f = await file('advisor_session.json');
    if (!await f.exists()) return {};
    final data = Map<String, dynamic>.from(
      jsonDecode(await f.readAsString()) as Map,
    );
    if (Platform.isIOS) {
      final secure = await native.invokeMethod<String>('readSession');
      if (secure != null) {
        return Map<String, dynamic>.from(jsonDecode(secure) as Map);
      }
      if ((data['token'] as String? ?? '').isNotEmpty) {
        await native.invokeMethod('storeSession', jsonEncode(data));
        await f.writeAsString(
          jsonEncode({'server': data['server'], 'account': data['account']}),
          flush: true,
        );
      }
    }
    return data;
  }

  static Future<void> saveSession(Map<String, dynamic> data) async {
    final f = await file('advisor_session.json');
    if (Platform.isIOS) {
      await native.invokeMethod('storeSession', jsonEncode(data));
      await f.writeAsString(
        jsonEncode({'server': data['server'], 'account': data['account']}),
        flush: true,
      );
    } else {
      await f.writeAsString(jsonEncode(data), flush: true);
    }
  }

  static Future<void> clearSession(String server, String account) async {
    if (Platform.isIOS) await native.invokeMethod('clearSession');
    await (await file('advisor_session.json')).writeAsString(
      jsonEncode({'server': server, 'account': account}),
      flush: true,
    );
  }

  static Future<File> workspaceFile(String scope) =>
      file('workspace-${Uri.encodeComponent(scope)}.json');

  static Future<void> preview(File file) async {
    if (!Platform.isIOS) {
      throw PlatformException(code: 'ios_only', message: '请用系统分享打开文件');
    }
    await native.invokeMethod('previewFile', file.path);
  }
}
