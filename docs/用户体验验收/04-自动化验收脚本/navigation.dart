import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 从平台通道投递 Android 返回事件，同时检查框架是否处理了该事件。
Future<bool> systemBack() async {
  const ch = SystemChannels.navigation;
  final reply = await TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        ch.name,
        ch.codec.encodeMethodCall(const MethodCall('popRoute')),
        null,
      );
  return reply != null && ch.codec.decodeEnvelope(reply) == true;
}
