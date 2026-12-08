/// Typed domain exceptions for Phone Bridge.
class PhoneBridgeException implements Exception {
  final String message;
  final String code;

  const PhoneBridgeException(this.message, {this.code = 'UNKNOWN'});

  @override
  String toString() => 'PhoneBridgeException($code): $message';
}

class AuthenticationException extends PhoneBridgeException {
  const AuthenticationException(super.message) : super(code: 'AUTH_FAILED');
}

class ReplayAttackException extends PhoneBridgeException {
  const ReplayAttackException(super.message) : super(code: 'REPLAY_DETECTED');
}

class NetworkDiscoveryException extends PhoneBridgeException {
  const NetworkDiscoveryException(super.message) : super(code: 'NETWORK_ERROR');
}

class PermissionDeniedException extends PhoneBridgeException {
  const PermissionDeniedException(super.message) : super(code: 'PERMISSION_DENIED');
}
