# Encryption question from Apple

`ITSAppUsesNonExemptEncryption` is `false` in `ios/Runner/Info.plist`. Checked on December 31, 2026.

**What the app does.** It signs codes and checks signatures with ML-DSA (FIPS 204), and uses SHA-256 to compare data.
It keeps the contents of codes readable for everyone and encrypts nothing. The signing key is kept by the iPhone's own
Keychain. Purchases go through Apple's StoreKit.

**Why the answer is "no".**

- Apple: set the key to `NO` if the app, with its libraries, "doesn't use encryption, or if it only uses forms of
  encryption that are exempt from export compliance documentation requirements".
  https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations
- The US export office (BIS): "Digital signature, data integrity and non-repudiation functions are also not covered by
  Cat. 5, Part 2", the part of the rules about encryption.
  https://www.bis.gov/learn-support/encryption-controls/cryptography-for-data-confidentiality

**One point to know.** Apple's table asks for a French declaration when an app has a standard *encryption* algorithm that
is not part of iOS. It does not mention signatures. We read it as not applying, because ML-DSA cannot encrypt.
https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption

This is our reading, not legal advice. The owner gives this answer to Apple. If the app ever encrypts what is in a code,
the answer changes.
