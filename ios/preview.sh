set -eu
id=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next(d["udid"] for k,ds in json.load(sys.stdin)["devices"].items() if "iOS" in k for d in ds if "iPhone" in d["name"]))')
xcrun simctl boot "$id"
xcodebuild -project Otsukai.xcodeproj -scheme Otsukai -configuration Debug -destination "platform=iOS Simulator,id=$id" -derivedDataPath build CODE_SIGNING_ALLOWED=NO build -quiet
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" build/Build/Products/Debug-iphonesimulator/Otsukai.app
mkdir -p screens
xcrun simctl launch "$id" jp.otsukai.local -sample
sleep 3
for i in 1 2 3 4 5; do
  xcrun simctl io "$id" screenshot "screens/$i.png"
  sleep 3
done
for i in 1 2 4 5; do
  sips -Z 690 -s format jpeg -s formatOptions 65 "screens/$i.png" --out "$i.jpg" >/dev/null
  echo "screen$i"
  base64 -i "$i.jpg" -b 4000
  echo endscreen
done
