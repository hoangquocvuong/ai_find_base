#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo 'Use macOS with Xcode and Flutter'; exit 1; }
: "${BASECOC_IOS_GOOGLE_CLIENT_ID:?Missing iOS OAuth client}"
: "${BASECOC_GOOGLE_SERVER_CLIENT_ID:?Missing web OAuth client}"
: "${BASECOC_IOS_REWARDED_AD_UNIT:?Missing iOS rewarded unit}"
: "${BASECOC_IOS_BANNER_AD_UNIT:?Missing iOS banner unit}"
flutter pub get
flutter test test/source_v11_test.dart
flutter build ipa --release --build-number="${IOS_BUILD_NUMBER:-11}" \
  --dart-define="BASECOC_IOS_GOOGLE_CLIENT_ID=$BASECOC_IOS_GOOGLE_CLIENT_ID" \
  --dart-define="BASECOC_GOOGLE_SERVER_CLIENT_ID=$BASECOC_GOOGLE_SERVER_CLIENT_ID" \
  --dart-define="BASECOC_IOS_REWARDED_AD_UNIT=$BASECOC_IOS_REWARDED_AD_UNIT" \
  --dart-define="BASECOC_IOS_BANNER_AD_UNIT=$BASECOC_IOS_BANNER_AD_UNIT" \
  --export-options-plist="${IOS_EXPORT_PLIST:-ios/export_options.plist}"
