#!/usr/bin/env bash
# tools/sample-radar.sh
# sample-radar.sh：10 秒看清一个 Sample 的项目坐标
S=$(cd "${1:?用法: bash sample-radar.sh <sample 目录>}" && pwd)

echo "== 1. 工程坐标（应用信息 + SDK 版本）"
grep -E '"(bundleName|versionName|versionCode)"' "$S/AppScope/app.json5"
grep -E '"(compatibleSdkVersion|targetSdkVersion)"' "$S/build-profile.json5"

echo "== 2. 入口（mainElement + main_pages.json）"
grep -E '"(mainElement|srcEntry)"' "$S/entry/src/main/module.json5" | head -2 | sed 's/^ *//'
cat "$S/entry/src/main/resources/base/profile/main_pages.json"

echo "== 3. 能力与权限"
grep -E 'ohos\.permission\.|backgroundModes|"type": "' "$S/entry/src/main/module.json5" | sed 's/^ *//'

echo "== 4. entry 依赖（oh-package.json5）"
sed -n '1,15p' "$S/entry/oh-package.json5"

echo "== 5. 代码量（.ets，按行数降序）"
cd "$S" && find entry/src/main/ets -name '*.ets' -exec wc -l {} + | sort -rn | sed -n '1,6p'

echo "== 6. README 的约束"
grep -E 'HarmonyOS系统|DevEco Studio版本|SDK版本|支持设备' "$S/README.md"
