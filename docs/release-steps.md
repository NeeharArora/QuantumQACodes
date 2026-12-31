# Steps to the App Store

For the owner. All of it works from Windows and an iPhone. GitHub's Macs build the app.

## Once, at Apple and GitHub

1. Go to https://developer.apple.com/account, open Identifiers and add an App ID: name `Color QR 4u`, bundle ID `com.colorqr4u.app` (explicit). No capability needs to be switched on.
2. Go to https://appstoreconnect.apple.com, open Apps, press + and choose New App: iOS, name `Color QR 4u`, English (U.S.), the bundle ID from step 1, SKU `colorqr4u`. If the name is taken, use `Color QR 4u: Signed Codes`.
3. In the GitHub repository, open Settings, Secrets and variables, Actions. Add `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`. They are the same four values as for the other apps. The last one is all the text of the saved `.p8` file. Never paste them into a chat.
4. Put the support and privacy pages online. `python3 tool/build_site.py "Color QR 4u" ADDRESS OUT_FOLDER` makes them. They belong in the folder `color-qr-4u` of the repository `neehararora.github.io`.

## For each version

1. In GitHub, open Actions, `iPhone app`, Run workflow. Look at the pictures it keeps.
2. Run `Send to App Store Connect` with the version number.
3. After about 15 minutes, run `Show App Store Connect status`. The build should be `VALID`.
4. In App Store Connect, open TestFlight, make an internal group with yourself in it, and install the app on your iPhone with the TestFlight app.
5. Test on the iPhone: scan a black-and-white code and a color code from paper and from a screen, sign a code, check it in airplane mode, save and share a code, and buy a coffee. Purchases in TestFlight cost nothing.

## For the App Store

1. Put the pictures into `docs/store`: `1-….jpg` to `9-….jpg`, each 1320 x 2868, and `review-coffee.jpg`, which shows the coffee screen.
2. Read `docs/app-store-texts.md` and `docs/export-compliance.md`. Then check the answers about age and third-party content in `tool/fill_store_page.py`. They are legal answers and need your yes.
3. Run `Fill in the App Store page` with the steps `answers coffee pictures version` and the build number.
4. In App Store Connect, open App Privacy and answer `Data Not Collected`.
5. On the version's page, add `color_qr_coffee` under In-App Purchases. The first purchase must be sent together with the version.
6. Press Add for Review, then Submit. No workflow does this for you.
7. During the review, upload no build and change nothing on the page.
