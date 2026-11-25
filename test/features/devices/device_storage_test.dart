import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('first launch removes the token retained by Keychain', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'device_token': 'old-token'});
    final storage = DeviceStorage();

    await storage.ensureInstalled();
    expect(await storage.readToken(), isNull);

    await storage.saveToken('new-token', deviceId: 'new-id');
    await DeviceStorage().ensureInstalled();
    expect(await DeviceStorage().readToken(), 'new-token');
    expect(await DeviceStorage().readDeviceId(), 'new-id');
    expect((await SharedPreferences.getInstance()).getKeys(), {
      'device_storage_installed',
    });
  });

  test('clearing a token does not clear unrelated secure data', () async {
    SharedPreferences.setMockInitialValues({'device_storage_installed': true});
    FlutterSecureStorage.setMockInitialValues({
      'device_token': 'old-token',
      'unrelated': 'keep',
    });
    final storage = DeviceStorage();
    expect(await storage.readToken(), 'old-token');
    expect(await storage.readDeviceId(), isNull);
    await storage.saveToken('paired-token', deviceId: 'paired-id');
    await storage.clearToken();
    expect(await storage.readToken(), isNull);
    expect(await storage.readDeviceId(), isNull);
    expect(await const FlutterSecureStorage().read(key: 'unrelated'), 'keep');
  });
}
