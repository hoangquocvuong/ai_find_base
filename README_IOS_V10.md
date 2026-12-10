# AI Base Finder for iOS — V10 integration

Open this Flutter project on macOS. The iOS entry screen loads the shared AI Search Worker. The existing Flutter screens are retained for the other platforms. The iOS Bundle ID is `com.cocbase.aifindbase`.

## Worker
Apply the patch to a copy of the current Worker source. It removes SNAP if present and adds a separate iOS page mode. It retains the web and Android account routes and disables web checkout in the iOS client. Review the diff and test the Worker before deploying it to search.basecoc.net.

```bash
python3 worker-integration/enable_ios.py /path/to/src/worker.android.decodefix.js
node --input-type=module --check < /path/to/src/worker.android.decodefix.js
```

## Xcode and OAuth

1. Register an iOS OAuth client for `com.cocbase.aifindbase`. Add its reversed client ID as a Runner URL scheme in Xcode. Use the web/server client ID already accepted by the shared login endpoint.
2. Run `flutter pub get`, then open `ios/Runner.xcworkspace` to select the existing Apple signing team.
3. Run on iPhone or iPad after configuring the Worker.

```bash
flutter run --dart-define=BASECOC_IOS_GOOGLE_CLIENT_ID=YOUR_IOS_CLIENT_ID --dart-define=BASECOC_GOOGLE_SERVER_CLIENT_ID=YOUR_SERVER_CLIENT_ID
```

Check native sign-in, upload, exact and similar results, signed-in history and saved bases, latest bases, sign-out, and verified Clash of Clans links. Test HEIC and large photos using the live uploader.

This is an integration candidate. It has no StoreKit purchase flow and has not been built or signed in Xcode. Confirm App Store login requirements and implement the applicable account and purchase flows before release. Use the next available marketing version and build number in App Store Connect.

## GitHub and Codemagic

Publish the project root containing `pubspec.yaml` and `codemagic.yaml` to a private GitHub repository. In Codemagic, connect the GitHub repository, select its branch and run the **AI Base Finder iOS - Compile check** workflow. It builds an unsigned release. It does not upload to App Store Connect or TestFlight.

For a signed IPA, configure the existing App Store Connect integration, distribution certificate and provisioning profile for `com.cocbase.aifindbase`. Configure the iOS OAuth client and URL scheme before making a build for login testing. The unsigned workflow deliberately uses no account credentials.
