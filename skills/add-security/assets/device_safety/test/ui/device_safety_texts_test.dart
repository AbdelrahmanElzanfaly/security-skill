import 'package:device_safety/device_safety.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DeviceBlockedTexts blocked(
    DeviceThreat threat, {
    String? language = 'en',
    TargetPlatform platform = TargetPlatform.android,
  }) => DeviceBlockedTexts.defaults(
    threat,
    appName: 'Acme',
    locale: language == null ? null : Locale(language),
    platform: platform,
  );

  group('The blocked page\'s words', () {
    test('name the check that stopped the app, in English', () {
      expect(
        {
          for (final threat in DeviceThreat.values)
            threat: blocked(threat).reason,
        },
        {
          DeviceThreat.hooked: 'Reason: a tool is interfering with the app',
          DeviceThreat.modified: 'Reason: the app has been modified',
          DeviceThreat.debugged: 'Reason: a debugger is attached to the app',
          DeviceThreat.rooted: 'Reason: the phone is rooted',
          DeviceThreat.emulator: 'Reason: Acme is running on an emulator',
          DeviceThreat.copied:
              "Reason: the app's data was copied from another phone",
          DeviceThreat.sideloaded:
              "Reason: Acme wasn't installed from the App Store or Google Play",
          DeviceThreat.unobfuscated:
              "Reason: this copy of Acme isn't protected",
          DeviceThreat.unchecked: "Reason: the safety checks didn't finish",
        },
      );
    });

    test('in an iPhone\'s words on an iPhone, and only there', () {
      String reason(DeviceThreat threat) =>
          blocked(threat, platform: TargetPlatform.iOS).reason;

      expect(reason(DeviceThreat.rooted), 'Reason: the phone is jailbroken');
      expect(
        reason(DeviceThreat.emulator),
        'Reason: Acme is running on a simulator',
      );
      expect(reason(DeviceThreat.hooked), blocked(DeviceThreat.hooked).reason);
    });

    test('and in Arabic', () {
      expect(
        {
          for (final threat in DeviceThreat.values)
            threat: blocked(threat, language: 'ar').reason,
        },
        {
          DeviceThreat.hooked: 'السبب: أداة تتدخل في عمل التطبيق',
          DeviceThreat.modified: 'السبب: تم تعديل التطبيق',
          DeviceThreat.debugged: 'السبب: أداة تصحيح متصلة بالتطبيق',
          DeviceThreat.rooted: 'السبب: تم كسر حماية الهاتف',
          DeviceThreat.emulator: 'السبب: يعمل Acme على محاكي',
          DeviceThreat.copied: 'السبب: تم نسخ بيانات التطبيق من هاتف آخر',
          DeviceThreat.sideloaded:
              'السبب: لم يتم تثبيت Acme من App Store أو Google Play',
          DeviceThreat.unobfuscated: 'السبب: هذه النسخة من Acme غير محمية',
          DeviceThreat.unchecked: 'السبب: لم تكتمل فحوصات الأمان',
        },
      );
    });

    for (final language in ['en', 'ar']) {
      test('say what to do about it: another phone, the app installed again, '
          'or opened again ($language)', () {
        final another = blocked(DeviceThreat.modified, language: language);
        final again = blocked(DeviceThreat.copied, language: language);
        final reopened = blocked(DeviceThreat.unchecked, language: language);

        expect({another.body, again.body, reopened.body}, hasLength(3));
        expect(again.title, another.title);
        expect(reopened.title, isNot(another.title));
        for (final threat in DeviceThreat.values) {
          final texts = blocked(threat, language: language);
          expect(texts.title, contains('Acme'), reason: threat.name);
          expect(texts.body, contains('Acme'), reason: threat.name);
          expect(texts.closing, contains('Acme'), reason: threat.name);
          if (threat != DeviceThreat.copied &&
              threat != DeviceThreat.unchecked) {
            expect(texts.body, another.body, reason: threat.name);
          }
        }
      });
    }

    test('are English where the app\'s language is neither, or not known', () {
      final english = blocked(DeviceThreat.hooked);

      expect(blocked(DeviceThreat.hooked, language: 'fr'), english);
      expect(blocked(DeviceThreat.hooked, language: null), english);
    });

    test('change one at a time', () {
      final texts = blocked(DeviceThreat.hooked);

      final changed = texts.copyWith(title: 'Stopped');

      expect(changed.title, 'Stopped');
      expect(changed.body, texts.body);
      expect(changed.closing, texts.closing);
      expect(changed.reason, texts.reason);
      expect(texts.copyWith(), texts);
      expect(
        texts.copyWith(body: 'b', closing: 'c', reason: 'r'),
        DeviceBlockedTexts(
          title: texts.title,
          body: 'b',
          closing: 'c',
          reason: 'r',
        ),
      );
    });
  });

  group('The warning\'s words', () {
    DeviceWarningTexts warning(String language, TargetPlatform platform) =>
        DeviceWarningTexts.defaults(
          appName: 'Acme',
          locale: Locale(language),
          platform: platform,
        );

    test('say rooted on Android and jailbroken on an iPhone', () {
      final rooted = warning('en', TargetPlatform.android);
      final jailbroken = warning('en', TargetPlatform.iOS);

      expect(rooted.title, 'This phone is rooted');
      expect(
        rooted.body,
        'Rooting removes the protections that keep other apps away from '
        "Acme. You are safer on a phone that isn't rooted.",
      );
      expect(jailbroken.title, 'This phone is jailbroken');
      expect(
        jailbroken.body,
        'Jailbreaking removes the protections that keep other apps away from '
        "Acme. You are safer on a phone that isn't jailbroken.",
      );
      expect(rooted.action, 'I understand');
      expect(rooted.close, 'Close');
    });

    test('in Arabic one wording serves both', () {
      final arabic = warning('ar', TargetPlatform.android);

      expect(arabic, warning('ar', TargetPlatform.iOS));
      expect(arabic.title, 'تم كسر حماية هذا الهاتف');
      expect(arabic.body, contains('Acme'));
      expect(arabic.action, 'فهمت');
      expect(arabic.close, 'إغلاق');
    });

    test('change one at a time', () {
      final texts = warning('en', TargetPlatform.android);

      expect(texts.copyWith(), texts);
      final changed = texts.copyWith(
        title: 't',
        body: 'b',
        action: 'a',
        close: 'c',
      );
      expect(
        changed,
        const DeviceWarningTexts(
          title: 't',
          body: 'b',
          action: 'a',
          close: 'c',
        ),
      );
    });
  });
}
