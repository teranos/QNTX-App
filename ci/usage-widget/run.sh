#!/usr/bin/env bash
# "cant we make it easier on me, in terms of being able to test most testable mechanical things, before its like, live on my phone ??"
#
# 「[Opus 5.6] The widget on a simulated iPhone's Home Screen, reading node.py and tapped by Home/Home.swift. What was seen」
# 「[Opus 5.6] is left in seen/.」
#
#   「[Opus 5.6] ISLAND=<ios-common's island/> run.sh <the simulated iPhone's id> [again]」
#
# 「[Opus 5.6] again leaves the phone running, with the widget where it was put before.」
set -euo pipefail
cd "$(dirname "$0")"
phone=$1
mkdir -p .cache
rm -rf seen .cache/run.xcresult
mkdir seen
# 「[Opus 5.6] so_far <what>: said with how many seconds into the run it is.」
so_far() { echo "$SECONDS s: $1"; }

# 「[Opus 5.6] A shell in Intel mode has all of it built that way, and slower.」
native=()
arch=$(uname -m)
if [ "$(sysctl -n hw.optional.arm64 2> /dev/null || echo 0)" = 1 ]; then
  native=(arch -arm64)
  arch=arm64
fi

taps_written_here() {
cat > "$products/run.xctestrun" <<X
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Home</key><dict>
<key>TestBundlePath</key><string>__TESTHOST__/PlugIns/Home.xctest</string>
<key>TestHostPath</key><string>__TESTROOT__/Debug-iphonesimulator/Home-Runner.app</string>
<key>TestHostBundleIdentifier</key><string>nl.abcd.usagewidget.Home.xctrunner</string>
<key>UITargetAppPath</key><string>__TESTROOT__/Debug-iphonesimulator/UsageWidgetRun.app</string>
<key>IsUITestBundle</key><true/>
<key>IsXCTRunnerHostedTestBundle</key><true/>
<key>ProductModuleName</key><string>Home</string>
<key>TestingEnvironmentVariables</key><dict/>
</dict></dict></plist>
X
}

builds() {
  # 「[Opus 5.6] An Xcode older than 27 does not know whether a Dynamic Island is limited in width. Nothing of this widget asks.」
  rsync -a --delete "${ISLAND:?names the island/ of ios-common}/" .cache/island/
  if [ "$(xcrun --sdk iphonesimulator --show-sdk-version | cut -d. -f1)" -lt 27 ]; then
    python3 -I older.py .cache/island/widget/Axioma.swift
  fi
  export ISLAND="$PWD/.cache/island"

  xcodegen generate --quiet
  # 「[Opus 5.6] An iPhone under the iOS of this Xcode is one its scheme knows, and Xcode says itself how the taps are run on it.」
  local knows build=() at=(-clonedSourcePackagesDirPath .cache/built/SourcePackages COMPILER_INDEX_STORE_ENABLE=NO)
  knows=$(${native[@]+"${native[@]}"} xcodebuild -showdestinations -project UsageWidgetRun.xcodeproj -scheme UsageWidgetRun \
    -clonedSourcePackagesDirPath .cache/built/SourcePackages 2> /dev/null || true)
  case "$knows" in
    *"id:$phone"*)
      products=.cache/by-scheme/Build/Products
      build=(build-for-testing -scheme UsageWidgetRun -destination "id=$phone" -derivedDataPath .cache/by-scheme ENABLE_DEBUG_DYLIB=NO)
      ;;
    # 「[Opus 5.6] An older one it does not know: built by target, and how the taps are run is written here.」
    *)
      products=.cache/products
      build=(build -target UsageWidgetRun -target Home -sdk iphonesimulator -configuration Debug ARCHS="$arch"
        SYMROOT="$PWD/.cache/products" OBJROOT="$PWD/.cache/objects")
      ;;
  esac
  rm -f "$products"/*.xctestrun
  ${native[@]+"${native[@]}"} xcodebuild "${build[@]}" "${at[@]}" -project UsageWidgetRun.xcodeproj \
    > .cache/build.log 2>&1 || { grep -F "error:" .cache/build.log | sort -u; tail -20 .cache/build.log; exit 1; }
  [ "$products" = .cache/products ] || return 0
  taps_written_here
}

stands() {
  # 「[Opus 5.6] The Home Screen is read as the phone starts.」
  xcrun simctl shutdown "$phone"
  python3 -I home.py "$phone"
  xcrun simctl boot "$phone"
  xcrun simctl bootstatus "$phone" -b > /dev/null
}

builds
so_far "built, $products"

[ -f .cache/node.pem ] || openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=localhost \
  -addext "subjectAltName=DNS:localhost" -addext "extendedKeyUsage=serverAuth" -keyout .cache/node.key -out .cache/node.pem 2> .cache/openssl.log
: > .cache/asked.log
python3 node.py .cache/node.pem .cache/node.key .cache/asked.log & node=$!
trap 'kill $node' EXIT
xcrun simctl bootstatus "$phone" -b > /dev/null
xcrun simctl keychain "$phone" add-root-cert .cache/node.pem
xcrun simctl install "$phone" "$products/Debug-iphonesimulator/UsageWidgetRun.app"
so_far "installed"
[ "${2:-}" = again ] || stands
so_far "the widget is on the Home Screen"

# 「[Opus 5.6] waits_for <words>: until the node was asked for them, five minutes at most. On GitHub's Mac nothing was asked in」
# 「[Opus 5.6] two (run 52338559194), and nothing said why: what the phone showed and what the app logged is kept now.」
waits_for() {
  for _ in $(seq 300); do
    if grep -qF -- "$1" .cache/asked.log; then
      so_far "the node was asked $1"
      return 0
    fi
    sleep 1
  done
  so_far "the node was not asked in five minutes: $1"
  cat .cache/asked.log
  xcrun simctl io "$phone" screenshot seen/not-asked.png > /dev/null 2>&1 || echo "no picture was taken"
  xcrun simctl spawn "$phone" log show --last 6m --style compact --predicate 'process == "UsageWidgetRun"' > seen/not-asked.txt 2>&1 ||
    echo "what the app logged was not read"
  tail -20 seen/not-asked.txt
  return 1
}
# 「[Opus 5.6] Its page is logged in once it stands. Opened again after that, the app keeps the page's session where the」
# 「[Opus 5.6] widget reads it, and has the widget drawn, which asks the node.」
xcrun simctl launch --terminate-running-process "$phone" nl.abcd.usagewidget.run > /dev/null
waits_for "GET / 200"
sleep 2
xcrun simctl launch "$phone" com.apple.Preferences > /dev/null
xcrun simctl launch "$phone" nl.abcd.usagewidget.run > /dev/null
waits_for "GET /api/usage/widget"

passed=0
${native[@]+"${native[@]}"} xcodebuild test-without-building -xctestrun "$(echo "$products"/*.xctestrun)" -destination "id=$phone" \
  -resultBundlePath .cache/run.xcresult > .cache/test.log 2>&1 || passed=$?
[ ! -d .cache/run.xcresult ] || xcrun xcresulttool export attachments --path .cache/run.xcresult --output-path seen
# 「[Opus 5.6] Why it ended as it did is said here, and is kept whole beside the pictures.」
cp .cache/test.log seen/taps.txt
xcrun simctl io "$phone" screenshot seen/at-the-end.png > /dev/null 2>&1 || echo "no picture was taken at the end"
if [ "$passed" != 0 ]; then
  grep -F "error:" .cache/test.log || true
  tail -60 .cache/test.log
fi
so_far "the run ended with $passed; the node was asked:"
cat .cache/asked.log
exit "$passed"
