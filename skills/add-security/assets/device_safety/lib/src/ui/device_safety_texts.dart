import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';

import '../checks/device_threat.dart';

/// Gives the blocked page the app's own words for [threat], from the ones
/// it comes with: `(threat, defaults) => defaults.copyWith(title: ...)`.
///
/// Asked each time the page builds, so it follows the app's language.
typedef DeviceBlockedTextsOf =
    DeviceBlockedTexts Function(
      DeviceThreat threat,
      DeviceBlockedTexts defaults,
    );

/// Gives the warning the app's own words, from the ones it comes with. Asked
/// each time the warning builds, as [DeviceBlockedTextsOf].
typedef DeviceWarningTextsOf =
    DeviceWarningTexts Function(DeviceWarningTexts defaults);

/// The words of the blocked page.
class DeviceBlockedTexts extends Equatable {
  const DeviceBlockedTexts({
    required this.title,
    required this.body,
    required this.closing,
    required this.reason,
  });

  /// The words the page comes with, for an app called [appName] that stopped
  /// for [threat]: Arabic where [locale] is, English anywhere else. An
  /// iPhone is jailbroken and has a simulator ([platform]); any other phone
  /// is rooted and has an emulator.
  factory DeviceBlockedTexts.defaults(
    DeviceThreat threat, {
    required String appName,
    required Locale? locale,
    required TargetPlatform platform,
  }) =>
      _isArabic(locale)
          ? _arabicBlocked(threat, appName)
          : _englishBlocked(
            threat,
            appName,
            isIos: platform == TargetPlatform.iOS,
          );

  /// That the app stopped, or could not check the phone.
  final String title;

  /// What it means, and what to do about it.
  final String body;

  /// That the app is about to close by itself.
  final String closing;

  /// Which check stopped it, so support can tell from a screenshot.
  final String reason;

  DeviceBlockedTexts copyWith({
    String? title,
    String? body,
    String? closing,
    String? reason,
  }) => DeviceBlockedTexts(
    title: title ?? this.title,
    body: body ?? this.body,
    closing: closing ?? this.closing,
    reason: reason ?? this.reason,
  );

  @override
  List<Object?> get props => [title, body, closing, reason];
}

/// The words of the warning that the phone is rooted or jailbroken.
class DeviceWarningTexts extends Equatable {
  const DeviceWarningTexts({
    required this.title,
    required this.body,
    required this.action,
    required this.close,
  });

  /// The words the warning comes with, as [DeviceBlockedTexts.defaults].
  factory DeviceWarningTexts.defaults({
    required String appName,
    required Locale? locale,
    required TargetPlatform platform,
  }) {
    if (_isArabic(locale)) {
      return DeviceWarningTexts(
        title: 'تم كسر حماية هذا الهاتف',
        body:
            'كسر الحماية يزيل ما يمنع التطبيقات الأخرى من الوصول إلى '
            '$appName. أنت أكثر أمانًا على هاتف لم تُكسر حمايته.',
        action: 'فهمت',
        close: 'إغلاق',
      );
    }
    final isIos = platform == TargetPlatform.iOS;
    final doing = isIos ? 'Jailbreaking' : 'Rooting';
    final done = isIos ? 'jailbroken' : 'rooted';
    return DeviceWarningTexts(
      title: 'This phone is $done',
      body:
          '$doing removes the protections that keep other apps away from '
          "$appName. You are safer on a phone that isn't $done.",
      action: 'I understand',
      close: 'Close',
    );
  }

  final String title;
  final String body;

  /// The button that closes it.
  final String action;

  /// The label, for screen readers, of the cross that closes it too.
  final String close;

  DeviceWarningTexts copyWith({
    String? title,
    String? body,
    String? action,
    String? close,
  }) => DeviceWarningTexts(
    title: title ?? this.title,
    body: body ?? this.body,
    action: action ?? this.action,
    close: close ?? this.close,
  );

  @override
  List<Object?> get props => [title, body, action, close];
}

bool _isArabic(Locale? locale) => locale?.languageCode == 'ar';

DeviceBlockedTexts _englishBlocked(
  DeviceThreat threat,
  String app, {
  required bool isIos,
}) => DeviceBlockedTexts(
  title:
      threat == DeviceThreat.unchecked
          ? "$app couldn't check this phone"
          : "$app can't run on this device",
  body: switch (threat) {
    DeviceThreat.unchecked =>
      'For your safety, $app opens only after it checks that the app and the '
          'phone are safe. Close $app completely and open it again.',
    // Deleting the app is what empties the data that came with it.
    DeviceThreat.copied =>
      'For your safety, $app stops when its data comes from another phone. '
          'Delete $app, then install it again from the App Store or Google '
          'Play.',
    _ =>
      'For your safety, $app stops when the app or the phone has been '
          'modified. Install $app from the App Store or Google Play on a '
          "phone that hasn't been changed.",
  },
  closing: '$app will close in a few seconds.',
  reason: switch (threat) {
    DeviceThreat.hooked => 'Reason: a tool is interfering with the app',
    DeviceThreat.modified => 'Reason: the app has been modified',
    DeviceThreat.debugged => 'Reason: a debugger is attached to the app',
    DeviceThreat.rooted =>
      'Reason: the phone is ${isIos ? 'jailbroken' : 'rooted'}',
    DeviceThreat.emulator =>
      'Reason: $app is running on ${isIos ? 'a simulator' : 'an emulator'}',
    DeviceThreat.copied =>
      "Reason: the app's data was copied from another phone",
    DeviceThreat.sideloaded =>
      "Reason: $app wasn't installed from the App Store or Google Play",
    DeviceThreat.unobfuscated => "Reason: this copy of $app isn't protected",
    DeviceThreat.unchecked => "Reason: the safety checks didn't finish",
  },
);

DeviceBlockedTexts _arabicBlocked(DeviceThreat threat, String app) =>
    DeviceBlockedTexts(
      title:
          threat == DeviceThreat.unchecked
              ? 'تعذّر على $app فحص هذا الهاتف'
              : 'لا يمكن تشغيل $app على هذا الجهاز',
      body: switch (threat) {
        DeviceThreat.unchecked =>
          'لحمايتك، لا يفتح $app إلا بعد التأكد من أن التطبيق والهاتف آمنان. '
              'أغلق $app تمامًا ثم افتحه مرة أخرى.',
        DeviceThreat.copied =>
          'لحمايتك، يتوقف $app إذا كانت بياناته منقولة من هاتف آخر. احذف $app '
              'ثم ثبّته من جديد من App Store أو Google Play.',
        _ =>
          'لحمايتك، يتوقف $app عند تعديل التطبيق أو الهاتف. ثبّت $app من App '
              'Store أو Google Play على هاتف لم يتم تعديله.',
      },
      closing: 'سيُغلق $app خلال ثوانٍ قليلة.',
      reason: switch (threat) {
        DeviceThreat.hooked => 'السبب: أداة تتدخل في عمل التطبيق',
        DeviceThreat.modified => 'السبب: تم تعديل التطبيق',
        DeviceThreat.debugged => 'السبب: أداة تصحيح متصلة بالتطبيق',
        DeviceThreat.rooted => 'السبب: تم كسر حماية الهاتف',
        DeviceThreat.emulator => 'السبب: يعمل $app على محاكي',
        DeviceThreat.copied => 'السبب: تم نسخ بيانات التطبيق من هاتف آخر',
        DeviceThreat.sideloaded =>
          'السبب: لم يتم تثبيت $app من App Store أو Google Play',
        DeviceThreat.unobfuscated => 'السبب: هذه النسخة من $app غير محمية',
        DeviceThreat.unchecked => 'السبب: لم تكتمل فحوصات الأمان',
      },
    );
