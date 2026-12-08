import 'package:flutter/material.dart';

/// Bilingual (English & Arabic) localization with full RTL support.
class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  bool get isArabic => locale.languageCode == 'ar';

  String get appTitle => isArabic ? 'جسر الهاتف' : 'Phone Bridge';
  String get dashboard => isArabic ? 'لوحة التحكم' : 'Dashboard';
  String get pairing => isArabic ? 'الاقتران' : 'Pairing';
  String get messages => isArabic ? 'الرسائل' : 'Messages';
  String get calls => isArabic ? 'المكالمات' : 'Calls';
  String get settings => isArabic ? 'الإعدادات' : 'Settings';

  String get primaryDevice => isArabic ? 'الجهاز الأساسي (أندرويد)' : 'Primary Device (Android)';
  String get companionDevice => isArabic ? 'الجهاز المرافق (آيفون)' : 'Companion Device (iOS)';
  String get connectionStatus => isArabic ? 'حالة الاتصال' : 'Connection Status';
  String get connected => isArabic ? 'متصل' : 'Connected';
  String get connecting => isArabic ? 'جاري الاتصال...' : 'Connecting...';
  String get disconnected => isArabic ? 'غير متصل' : 'Disconnected';
  String get serverRunning => isArabic ? 'الخادم يعمل' : 'Server Running';
  String get serverStopped => isArabic ? 'الخادم متوقف' : 'Server Stopped';
  String get lastSync => isArabic ? 'آخر مزامنة' : 'Last Sync';
  String get never => isArabic ? 'أبداً' : 'Never';
  String get batteryLevel => isArabic ? 'مستوى البطارية' : 'Battery Level';
  String get quickActions => isArabic ? 'وصول سريع' : 'Quick Actions';
  String get sendTestPing => isArabic ? 'إرسال رسالة اختبار' : 'Send Test Message';
  String get mockMode => isArabic ? 'وضع المحاكاة' : 'Mock Test Mode';
  String get simulateSms => isArabic ? 'محاكاة رسالة SMS' : 'Simulate SMS';
  String get simulateCall => isArabic ? 'محاكاة مكالمة واردة' : 'Simulate Incoming Call';

  String get startServer => isArabic ? 'تشغيل الخادم المحلي' : 'Start Local Server';
  String get stopServer => isArabic ? 'إيقاف الخادم' : 'Stop Server';
  String get scanQr => isArabic ? 'مسح رمز QR' : 'Scan QR Code';
  String get manualPair => isArabic ? 'إدخال كود الاقتران يدوياً' : 'Enter Pairing Code Manually';
  String get unpairDevice => isArabic ? 'إلغاء الاقتران' : 'Unpair Device';
  String get pairedWith => isArabic ? 'مقترن مع' : 'Paired with';
  String get notPaired => isArabic ? 'غير مقترن بعد' : 'Not paired yet';
  String get selectRole => isArabic ? 'اختر دور هذا الجهاز' : 'Select Device Role';

  String get searchMessages => isArabic ? 'بحث في الرسائل...' : 'Search messages...';
  String get noMessages => isArabic ? 'لا توجد رسائل متزامنة بعد' : 'No synced messages yet';
  String get syncHistory => isArabic ? 'مزامنة السجل' : 'Sync History';

  String get noCalls => isArabic ? 'لا توجد إشعارات مكالمات بعد' : 'No call notifications yet';
  String get incomingCall => isArabic ? 'مكالمة واردة' : 'Incoming Call';
  String get missedCall => isArabic ? 'مكالمة فائتة' : 'Missed Call';
  String get callEnded => isArabic ? 'انتهت المكالمة' : 'Call Ended';
  String get voiceArchitectureNote => isArabic
      ? 'تنبيه: يعرض هذا التطبيق إشعارات المكالمات ولا يدعم الرد المباشر على مكالمات الشريحة عن بُعد.'
      : 'Note: Forwards cellular call alerts; direct remote GSM audio answering is restricted by Android/iOS.';

  String get connectionSettings => isArabic ? 'إعدادات الاتصال' : 'Connection Settings';
  String get securityPrivacy => isArabic ? 'الأمان والخصوصية' : 'Security & Privacy';
  String get permissions => isArabic ? 'الأذونات والموافقات' : 'Permissions & Consent';
  String get diagnosticLogs => isArabic ? 'سجل التشخيص' : 'Diagnostic Logs';
  String get language => isArabic ? 'اللغة' : 'Language';
  String get themeMode => isArabic ? 'المظهر' : 'Theme Mode';
  String get smsConsentTitle => isArabic ? 'موافقة مزامنة الرسائل' : 'SMS Sync Consent';
  String get callConsentTitle => isArabic ? 'موافقة إشعارات المكالمات' : 'Call Alert Consent';
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'ar'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async => AppLocalizations(locale);

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) => false;
}
