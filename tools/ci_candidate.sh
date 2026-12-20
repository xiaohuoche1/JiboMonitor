#!/bin/bash
set -Eeuo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
mkdir -p dist
NAME=JiboMonitor
VERSION=$(awk '/^Version:/{print $2}' layout/DEBIAN/control | tr -d "\r")
echo "building $NAME $VERSION"
publish() {
  rc=$?
  trap - EXIT
  set +e
  cp build-*.log dist/ 2>/dev/null
  git rev-parse HEAD > dist/SOURCE_COMMIT.txt
  printf '{"run_id":"%s","run_url":"https://github.com/%s/actions/runs/%s","build_exit":%s,"device_tested":false}\n' "$GITHUB_RUN_ID" "$GITHUB_REPOSITORY" "$GITHUB_RUN_ID" "$rc" > dist/RUN_INFO.json
  git archive --format=tar.gz HEAD > dist/$NAME-$VERSION-source.tar.gz
  (cd dist && shasum -a 256 *.deb *.tar.gz > SHA256SUMS.txt)
  target="delivery-$VERSION-$GITHUB_RUN_ID"
  work="$RUNNER_TEMP/jm-delivery-$GITHUB_RUN_ID"
  git config user.name jibo-ci
  git config user.email ci@jibo.local
  git worktree add --detach "$work" HEAD
  (cd "$work" && git checkout --orphan "$target" && git rm -rf . >/dev/null && cp -R "$ROOT/dist/." . && git add -f . && git commit -qm "$NAME $VERSION build $GITHUB_RUN_ID exit=$rc" && git push origin "HEAD:refs/heads/$target")
  pushed=$?
  if [ "$pushed" -ne 0 ]; then echo '::error::delivery push failed'; exit 1; fi
  exit "$rc"
}
trap publish EXIT
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
export HOMEBREW_NO_AUTO_UPDATE=1
for tool in ldid dpkg-deb; do
  if ! command -v "$tool" >/dev/null; then
    if [ "$tool" = ldid ]; then brew install ldid; else brew install dpkg; fi
  fi
done
export PATH="$(brew --prefix)/bin:$PATH"
for pair in 'theos/theos bdd2cd1d2fb7b749d43e4bd97df2e36fa2343bdd theos' 'roothide/theos 09a05c56b0d47aa2f1b2a9b56273fbaf6d9353c2 theos-rh'; do
  read -r repo rev dir <<< "$pair"
  dest="$RUNNER_TEMP/$dir"
  git init -q "$dest"
  git -C "$dest" remote add origin "https://github.com/$repo.git"
  git -C "$dest" fetch -q --depth 1 origin "$rev"
  git -C "$dest" checkout -q FETCH_HEAD
  git -C "$dest" submodule update --init --depth 1 vendor/include vendor/lib vendor/dm.pl vendor/logos vendor/templates
  sdk=$(xcrun --sdk iphoneos --show-sdk-path)
  ver=$(xcrun --sdk iphoneos --show-sdk-version)
  mkdir -p "$dest/sdks"
  ln -sfn "$sdk" "$dest/sdks/iPhoneOS$ver.sdk"
done
chmod 0755 layout/DEBIAN/postinst
python3 tools/verify_candidate.py
sh tools/precheck.sh
xcrun clang -Wall -Wextra -Werror -Iinclude tools/test_iokit_abi.c -framework CoreFoundation -o "$RUNNER_TEMP/test_iokit_abi"
"$RUNNER_TEMP/test_iokit_abi"
python3 tools/test_iokit_contract.py
python3 tools/test_bridge_process.py
xcrun clang -Wall -Wextra -Werror tools/test_inventory_walk.c -o "$RUNNER_TEMP/test_inventory_walk"
"$RUNNER_TEMP/test_inventory_walk"
for scheme in rootless roothide; do
  if [ "$scheme" = rootless ]; then export THEOS="$RUNNER_TEMP/theos"; else export THEOS="$RUNNER_TEMP/theos-rh"; fi
  rm -rf .theos packages
  if ! make clean package THEOS_PACKAGE_SCHEME="$scheme" THEOS_PACKAGE_DEBUG=0 FINALPACKAGE=1 THEOS_PACKAGE_USE_DM=1 > "build-$scheme.log" 2>&1; then
    tail -150 "build-$scheme.log"
    exit 1
  fi
  ls packages/*.deb
  python3 tools/collect_deb.py "$scheme"
  # collect_deb.py 固定输出 dist/JiboMonitor_<scheme>.deb，这里按英文测试包命名规范改名
  mv "dist/${NAME}_${scheme}.deb" "dist/$NAME-$VERSION-test-$scheme.deb"
  python3 tools/finalize_deb.py "dist/$NAME-$VERSION-test-$scheme.deb" "$scheme"
  python3 tools/verify_candidate.py "dist/$NAME-$VERSION-test-$scheme.deb" "$scheme"
done
printf 'JiboMonitor %s 卡顿修复测试包。请按越狱方式选择 rootless(无根) 或 roothide(隐根)。Apple SDK 构建，未上真机验证，详见 verification JSON 与 SHA256SUMS.txt。\n' "$VERSION" > dist/README.txt
