# Color QR 4u

An iPhone app that makes, signs, scans and checks codes. It works without internet, has no ads and needs no account.

- **Signed codes.** Each person has a key on their iPhone. Signatures use ML-DSA (FIPS 204), a published standard designed to resist quantum computers. The app runs on an ordinary phone and uses no quantum computer.
- **Batches.** One signature covers many tickets or labels, and each can be checked alone.
- **Color codes.** Three QR codes in the red, green and blue channel hold almost three times as much in the same space.

`docs/format.md` describes the codes.

## Limits

- A copy of a genuine code is also genuine. The app can't tell a copy from the original.
- A name in an identity code is what its maker typed. You decide whom to trust.
- A signature hides nothing. Everyone can read what is in a code.
- Only this app reads color codes, and they need good light and good printing.
- The key is on one iPhone only and not in backups. If it is lost, make a new one.

## Build

Flutter 3.50.4. Tests also need a C++ compiler, because `mldsa_native` and `flutter_zxing` compile their own code.

```
flutter pub get
flutter analyze
flutter test
```

GitHub Actions builds the iPhone app on a Mac for each pull request, and when the workflow `iPhone app` is started by hand. `--dart-define=SIMULATED_SHOP=true` gives pretend purchases for testing. Never use it for the App Store. `docs/release-steps.md` has the way to TestFlight and the App Store, and `tool/make_icon.py` draws the icon.

The only purchase is an optional tip, `color_qr_coffee`, which unlocks nothing (`lib/src/services/coffee.dart`).

## Credits

- [mldsa-native](https://github.com/pq-code-package/mldsa-native) (Apache-2.0, ISC or MIT), through the package `mldsa_native` (MIT)
- [zxing-cpp](https://github.com/zxing-cpp/zxing-cpp) (Apache-2.0), through the package `flutter_zxing` (MIT)
- `pubspec.yaml` lists the other packages. Their licenses are part of each package.

QR Code is a registered trademark of DENSO WAVE INCORPORATED.
