#!/bin/sh
# 生成 web/js/vendor/three-lite.js（three.js 的精简打包，MIT 许可）。
set -e
VER=0.187.0
DIR=$(mktemp -d)
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$DIR"
npm pack --silent "three@$VER" >/dev/null 2>&1 && mkdir three && tar xzf three-$VER.tgz -C three --strip-components 1
npm install --silent --no-save esbuild@0.24 >/dev/null
cp "$ROOT/tools/web/three-lite.js" entry.js
npx esbuild entry.js --bundle --minify --format=esm --alias:three=./three/build/three.module.js \
  --legal-comments=none --banner:js="/* three.js ${VER} (MIT) https://threejs.org — 精简打包，见 tools/web/build_three.sh */" \
  --outfile="$ROOT/web/js/vendor/three-lite.js"
cp three/LICENSE "$ROOT/web/js/vendor/three.LICENSE"
rm -rf "$DIR"
