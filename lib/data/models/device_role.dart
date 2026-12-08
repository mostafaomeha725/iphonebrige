/// Role assigned to a device in the Phone Bridge pair.
enum DeviceRole {
  primaryAndroid('primary_android', 'Primary Android'),
  companionIos('companion_ios', 'Companion iOS');

  final String wireName;
  final String displayName;

  const DeviceRole(this.wireName, this.displayName);

  static DeviceRole fromWire(String? value) {
    return DeviceRole.values.firstWhere(
      (r) => r.wireName == value,
      orElse: () => DeviceRole.companionIos,
    );
  }
}
