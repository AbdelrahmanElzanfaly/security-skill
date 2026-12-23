import 'package:device_safety/device_safety.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// A certificate's SHA-256, in Base64.
const _hash = 'yv66vgAAADQAyv66vgAAADQAyv66vgAAADQAyv66vgA=';

/// The app's identifier.
const _id = 'test.app';

void main() {
  group('DeviceSafetySettings.ofBuild', () {
    /// A build of the app: the one customers get when [isProd].
    DeviceSafetySettings build({
      required bool isProd,
      bool? isOnByDefault,
      bool isTurnedOn = false,
    }) => DeviceSafetySettings.ofBuild(
      androidId: 'android.id',
      iosId: 'ios.id',
      isProd: isProd,
      isOnByDefault: isOnByDefault,
      isTurnedOn: isTurnedOn,
    );

    test('the checks run in the build customers get, and in no other', () {
      expect(build(isProd: true).isOn, isTrue);
      expect(build(isProd: false).isOn, isFalse);
    });

    test('an app can say otherwise of either', () {
      expect(build(isProd: true, isOnByDefault: false).isOn, isFalse);
      expect(build(isProd: false, isOnByDefault: true).isOn, isTrue);
    });

    test('a build can turn them on in any case, to try them', () {
      expect(build(isProd: false, isTurnedOn: true).isOn, isTrue);
      expect(
        build(isProd: true, isOnByDefault: false, isTurnedOn: true).isOn,
        isTrue,
      );
    });

    test('a rooted phone, an emulator and an app from outside the stores '
        'stop only the build customers get, even where another turns the '
        'checks on', () {
      expect(build(isProd: true).stopsOnUnsafeDevice, isTrue);
      expect(
        build(isProd: false, isTurnedOn: true).stopsOnUnsafeDevice,
        isFalse,
      );
      expect(
        build(isProd: false, isOnByDefault: true).stopsOnUnsafeDevice,
        isFalse,
      );
    });

    test('the app is known by the identifiers it gives', () {
      final settings = build(isProd: true);

      expect(settings.androidId, 'android.id');
      expect(settings.iosId, 'ios.id');
    });

    test('no build is an audit build unless it is told so', () {
      expect(build(isProd: false, isTurnedOn: true).isAudit, isFalse);
      expect(build(isProd: true).isAudit, isFalse);
      expect(
        DeviceSafetySettings.ofBuild(
          androidId: _id,
          iosId: _id,
          isProd: false,
          isAudit: true,
        ).isAudit,
        isTrue,
      );
    });

    test('a build given nothing has nothing', () {
      final settings = build(isProd: true);

      expect(settings.reportsMail, isEmpty);
      expect(settings.iosTeamId, isEmpty);
      expect(settings.androidCertificateHashes, isEmpty);
      expect(settings.knowsAndroidSigner, isFalse);
    });

    test('what the build was given is read without the spaces around it, '
        'the certificates one by one', () {
      final settings = DeviceSafetySettings.ofBuild(
        androidId: _id,
        iosId: _id,
        isProd: true,
        reportsMail: ' security@app.test ',
        iosTeamId: ' TEAM123456 ',
        androidCertificates: ' $_hash , ,$_hash,',
      );

      expect(settings.reportsMail, 'security@app.test');
      expect(settings.iosTeamId, 'TEAM123456');
      expect(settings.androidCertificateHashes, [_hash, _hash]);
      expect(settings.knowsAndroidSigner, isTrue);
    });
  });

  group('DeviceSafetySettings.stopsFor', () {
    Map<DeviceThreat, bool> stops(DeviceSafetySettings settings) => {
      for (final threat in DeviceThreat.values)
        threat: settings.stopsFor(threat),
    };

    test('in the prod flavor, the app stops for everything found, and for '
        'checks that did not finish', () {
      expect(
        stops(
          const DeviceSafetySettings(
            isOn: true,
            androidId: _id,
            iosId: _id,
            stopsOnUnsafeDevice: true,
          ),
        ),
        {for (final threat in DeviceThreat.values) threat: true},
      );
    });

    test('in any other, a rooted phone, an emulator and an app from outside '
        'the stores do not stop it; copied data and a build that is not '
        'obfuscated still do', () {
      expect(
        stops(
          const DeviceSafetySettings(isOn: true, androidId: _id, iosId: _id),
        ),
        {
          DeviceThreat.hooked: true,
          DeviceThreat.modified: true,
          DeviceThreat.debugged: true,
          DeviceThreat.rooted: false,
          DeviceThreat.emulator: false,
          DeviceThreat.copied: true,
          DeviceThreat.sideloaded: false,
          DeviceThreat.unobfuscated: true,
          DeviceThreat.unchecked: true,
        },
      );
    });
  });

  group('an audit build', () {
    const audit = DeviceSafetySettings(
      isOn: true,
      androidId: _id,
      iosId: _id,
      isAudit: true,
      reportsMail: 'security@app.test',
    );

    test('stops on a rooted phone, as the prod flavor does, and still runs '
        'on an emulator', () {
      expect(audit.stopsFor(DeviceThreat.rooted), isTrue);
      expect(audit.stopsFor(DeviceThreat.emulator), isFalse);
      expect(audit.stopsFor(DeviceThreat.sideloaded), isFalse);
    });

    test('shows a rooted phone\'s screen for a minute, so the close is not '
        'taken for an answer to Frida; the rest close as anywhere', () {
      expect(
        audit.closesAppAfter(DeviceThreat.rooted),
        const Duration(minutes: 1),
      );
      for (final threat in DeviceThreat.values) {
        if (threat == DeviceThreat.rooted) continue;
        expect(audit.closesAppAfter(threat), threat.closesAppAfter);
      }
    });

    test('any other build closes after the threat\'s own time', () {
      const customers = DeviceSafetySettings(
        isOn: true,
        androidId: _id,
        iosId: _id,
        stopsOnUnsafeDevice: true,
      );

      for (final threat in DeviceThreat.values) {
        expect(customers.closesAppAfter(threat), threat.closesAppAfter);
      }
    });

    test('does not start in the prod flavor, the one customers get', () {
      const wrong = DeviceSafetySettings(
        isOn: true,
        androidId: _id,
        iosId: _id,
        stopsOnUnsafeDevice: true,
        isAudit: true,
        reportsMail: 'security@app.test',
      );

      expect(audit.problemOn(TargetPlatform.android), isNull);
      expect(
        wrong.problemOn(TargetPlatform.android),
        'DEVICE_SECURITY_AUDIT is set in the prod flavor, which is no audit '
        'build',
      );
    });

    test('is not equal to the same build without the switch', () {
      expect(
        audit,
        isNot(
          const DeviceSafetySettings(
            isOn: true,
            androidId: _id,
            iosId: _id,
            reportsMail: 'security@app.test',
          ),
        ),
      );
    });
  });

  group('DeviceSafetySettings.problemOn', () {
    const complete = DeviceSafetySettings(
      isOn: true,
      androidId: _id,
      iosId: _id,
      reportsMail: 'security@app.test',
      iosTeamId: 'TEAM123456',
      androidCertificateHashes: [_hash],
    );

    test('with the checks off, a build lacks nothing', () {
      const off = DeviceSafetySettings(isOn: false, androidId: _id, iosId: _id);

      expect(off.problemOn(TargetPlatform.android), isNull);
      expect(off.problemOn(TargetPlatform.iOS), isNull);
    });

    test('a complete build lacks nothing on either platform', () {
      expect(complete.problemOn(TargetPlatform.android), isNull);
      expect(complete.problemOn(TargetPlatform.iOS), isNull);
    });

    test('the address for the reports is needed everywhere', () {
      const settings = DeviceSafetySettings(
        isOn: true,
        androidId: _id,
        iosId: _id,
        iosTeamId: 'TEAM',
      );

      expect(
        settings.problemOn(TargetPlatform.android),
        'DEVICE_SECURITY_MAIL is not set',
      );
      expect(
        settings.problemOn(TargetPlatform.iOS),
        'DEVICE_SECURITY_MAIL is not set',
      );
    });

    for (final wrong in const [
      'security',
      'security@bank',
      '@bank.test',
      'security@app.test, other@bank.test',
      'security@@bank.test',
    ]) {
      test('an address that is not an e-mail address is a problem: $wrong', () {
        final settings = DeviceSafetySettings(
          isOn: true,
          androidId: _id,
          iosId: _id,
          reportsMail: wrong,
          iosTeamId: 'TEAM123456',
        );

        final problem =
            'DEVICE_SECURITY_MAIL holds "$wrong", which is not an e-mail '
            'address';
        expect(settings.problemOn(TargetPlatform.android), problem);
        expect(settings.problemOn(TargetPlatform.iOS), problem);
      });
    }

    test('an address the pipeline accepts is accepted here too', () {
      for (final mail in const [
        'security@app.test',
        'mobile.security+app@reports.bank.co',
      ]) {
        final settings = DeviceSafetySettings(
          isOn: true,
          androidId: _id,
          iosId: _id,
          reportsMail: mail,
          iosTeamId: 'TEAM123456',
        );

        expect(settings.problemOn(TargetPlatform.iOS), isNull, reason: mail);
      }
    });

    test('the Apple team is needed on iOS only', () {
      const settings = DeviceSafetySettings(
        isOn: true,
        androidId: _id,
        iosId: _id,
        reportsMail: 'security@app.test',
      );

      expect(
        settings.problemOn(TargetPlatform.iOS),
        'DEVICE_SECURITY_IOS_TEAM is not set',
      );
      expect(settings.problemOn(TargetPlatform.android), isNull);
    });

    test('each platform needs the app\'s identifier on it, and not the '
        'other one', () {
      const noAndroid = DeviceSafetySettings(
        isOn: true,
        androidId: '',
        iosId: _id,
        reportsMail: 'security@app.test',
        iosTeamId: 'TEAM123456',
      );
      const noIos = DeviceSafetySettings(
        isOn: true,
        androidId: _id,
        iosId: '',
        reportsMail: 'security@app.test',
        iosTeamId: 'TEAM123456',
      );

      expect(
        noAndroid.problemOn(TargetPlatform.android),
        'the app gives no androidId',
      );
      expect(noAndroid.problemOn(TargetPlatform.iOS), isNull);
      expect(noIos.problemOn(TargetPlatform.iOS), 'the app gives no iosId');
      expect(noIos.problemOn(TargetPlatform.android), isNull);
    });

    test('no Android certificate is not a problem: the checks start without '
        'telling a modified app', () {
      const settings = DeviceSafetySettings(
        isOn: true,
        androidId: _id,
        iosId: _id,
        reportsMail: 'security@app.test',
      );

      expect(settings.problemOn(TargetPlatform.android), isNull);
      expect(settings.knowsAndroidSigner, isFalse);
    });

    for (final wrong in const [
      'not base64 at all!',
      // A SHA-1, as `keytool` prints first.
      'yv66vgAAADQAyv66vgAAADQAyv4=',
      // The same SHA-256 in hex.
      'CAFEBABE00000034CAFEBABE00000034CAFEBABE00000034CAFEBABE00000034',
    ]) {
      test('a certificate that is not a SHA-256 in Base64 is a problem: '
          '$wrong', () {
        final settings = DeviceSafetySettings(
          isOn: true,
          androidId: _id,
          iosId: _id,
          reportsMail: 'security@app.test',
          androidCertificateHashes: [_hash, wrong],
        );

        expect(
          settings.problemOn(TargetPlatform.android),
          'DEVICE_SECURITY_ANDROID_CERTS holds "$wrong", which is not a '
          'SHA-256 in Base64',
        );
      });
    }
  });
}
