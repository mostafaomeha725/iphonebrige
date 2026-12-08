import 'dart:io';
import 'package:flutter/services.dart';
import '../constants/app_constants.dart';

/// Represents a discovered local network interface and IPv4 address.
class LocalNetworkInterface {
  final String name;
  final String ipAddress;
  final bool isLikelyHotspot;

  const LocalNetworkInterface({
    required this.name,
    required this.ipAddress,
    this.isLikelyHotspot = false,
  });

  @override
  String toString() => '$name: $ipAddress${isLikelyHotspot ? " (hotspot)" : ""}';
}

/// Dynamically detects the device's local IPv4 addresses without hardcoding 192.168.43.1.
class NetworkInfoService {
  static const MethodChannel _channel = MethodChannel(AppConstants.nativeMethodChannel);

  /// Queries native platform first, then falls back to Dart's NetworkInterface.list.
  Future<List<LocalNetworkInterface>> getLocalIpAddresses() async {
    final results = <LocalNetworkInterface>[];
    final seenIps = <String>{};

    try {
      final nativeList = await _channel.invokeMethod<List<dynamic>>('getLocalIpAddresses');
      if (nativeList != null) {
        for (final item in nativeList) {
          if (item is Map) {
            final name = (item['name'] ?? 'unknown').toString();
            final ip = (item['ip'] ?? '').toString();
            final isHotspot = item['isHotspot'] == true || _isHotspotInterfaceName(name);
            if (ip.isNotEmpty && !seenIps.contains(ip)) {
              seenIps.add(ip);
              results.add(LocalNetworkInterface(
                name: name,
                ipAddress: ip,
                isLikelyHotspot: isHotspot,
              ));
            }
          }
        }
      }
    } catch (_) {
      // Native channel may be unavailable in unit tests or unsupported desktop targets.
    }

    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !seenIps.contains(addr.address)) {
            seenIps.add(addr.address);
            results.add(LocalNetworkInterface(
              name: iface.name,
              ipAddress: addr.address,
              isLikelyHotspot: _isHotspotInterfaceName(iface.name),
            ));
          }
        }
      }
    } catch (_) {
      // Ignore if NetworkInterface.list fails in restricted test sandboxes.
    }

    // Prioritize likely hotspot / Wi-Fi interfaces first.
    results.sort((a, b) {
      if (a.isLikelyHotspot != b.isLikelyHotspot) {
        return a.isLikelyHotspot ? -1 : 1;
      }
      return a.name.compareTo(b.name);
    });

    return results;
  }

  /// Selects the best candidate IPv4 address for the local WebSocket server.
  Future<String?> getPrimaryLocalIp() async {
    final all = await getLocalIpAddresses();
    if (all.isEmpty) return null;
    return all.first.ipAddress;
  }

  bool _isHotspotInterfaceName(String name) {
    final lower = name.toLowerCase();
    return lower.contains('ap') ||
        lower.contains('swlan') ||
        lower.contains('wlan') ||
        lower.contains('softap') ||
        lower.contains('en0');
  }
}
