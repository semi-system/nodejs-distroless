#!/bin/sh
# Run inside the builder image. Its npm carries upgraded dependencies, so
# compare it with an unmodified copy of the same npm release: both must pack
# identical tarballs and install identical trees.
set -eu

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
export npm_config_audit=false npm_config_fund=false npm_config_update_notifier=false

mkdir stock
node -e '
  fetch(process.argv[1]).then(async res => {
    if (!res.ok) throw new Error(`${res.status} ${res.url}`)
    require("fs").writeFileSync("stock.tgz", Buffer.from(await res.arrayBuffer()))
  })' "https://registry.npmjs.org/npm/-/npm-$(npm --version).tgz"
tar -xzf stock.tgz -C stock --strip-components=1
stock() { node "$work/stock/bin/npm-cli.js" "$@"; }

tree() {
  (cd "$1" && find . -type f ! -name .package-lock.json -exec sha256sum {} + | sort -k2
   find . ! -name .package-lock.json -exec stat -c '%A %n' {} + | sort -k2)
}
same() { cmp "$1" "$2" || { diff "$1" "$2" | head -20; echo "FAIL: $3" >&2; exit 1; }; echo "ok: $3"; }

# pack: a bin, a nested folder, an empty file and one over 1 MiB.
mkdir -p pkg/bin pkg/lib/deep
cat > pkg/package.json <<'JSON'
{
  "name": "fixture",
  "version": "1.0.0",
  "bin": { "fixture": "bin/run.js" }
}
JSON
printf '#!/usr/bin/env node\nconsole.log("fixture ran")\n' > pkg/bin/run.js
: > pkg/lib/empty.js
head -c 3000000 /dev/zero | tr '\0' 'x' > pkg/lib/deep/large.txt
echo 'lib/ignored.js' > pkg/.gitignore
echo ignored > pkg/lib/ignored.js
(cd pkg && stock pack --silent --json --pack-destination "$work" > ../pack.stock)
mv fixture-1.0.0.tgz stock-fixture.tgz
(cd pkg && npm pack --silent --json --pack-destination "$work" > ../pack.image)
same stock-fixture.tgz fixture-1.0.0.tgz "npm pack writes the same tarball"
same pack.stock pack.image "npm pack reports the same contents"

# pack a manifest whose patchedDependencies must not be published.
cp -r pkg patched
node -e '
  const fs = require("fs"), f = "patched/package.json", p = JSON.parse(fs.readFileSync(f))
  p.name = "patched"
  p.patchedDependencies = { "left-pad@1.3.0": "patches/left-pad.patch" }
  fs.writeFileSync(f, JSON.stringify(p, null, 2) + "\n")'
(cd patched && stock pack --silent --pack-destination "$work" >/dev/null)
mv patched-1.0.0.tgz stock-patched.tgz
(cd patched && npm pack --silent --pack-destination "$work" >/dev/null)
same stock-patched.tgz patched-1.0.0.tgz "npm pack strips patchedDependencies"

# install, then ci, from the registry and from a local tarball.
mkdir a b
cat > a/package.json <<'JSON'
{
  "name": "app",
  "version": "1.0.0",
  "dependencies": {
    "fixture": "file:../fixture-1.0.0.tgz",
    "express": "4.21.2",
    "typescript": "5.6.3"
  }
}
JSON
cp a/package.json b/
(cd a && stock install --silent --cache "$work/cache-stock")
(cd b && npm install --silent --cache "$work/cache-image")
tree a > a.tree; tree b > b.tree
same a.tree b.tree "npm install writes the same tree"
(cd b && npm ci --silent --cache "$work/cache-image")
tree b > b.tree
same a.tree b.tree "npm ci writes the same tree"
(cd b && test "$(npx --no-install fixture)" = "fixture ran")
echo "ok: an installed bin runs"

# diff reads two tarballs.
stock diff --diff=ms@2.1.2 --diff=ms@2.1.3 > diff.stock
npm diff --diff=ms@2.1.2 --diff=ms@2.1.3 > diff.image
test -s diff.image
same diff.stock diff.image "npm diff prints the same diff"

# npm stage download needs a login, so check how it reads a tarball directly:
# entry events, delivered before end() returns.
if [ -d "$(npm root -g)/npm/node_modules/tar7-compat" ]; then
  node -e '
    const tar = require(process.argv[1])
    let name
    const stream = tar.t({
      onentry (entry) {
        if (entry.path !== "package/package.json") return entry.resume()
        const chunks = []
        entry.on("data", c => chunks.push(c))
        entry.on("end", () => { name = JSON.parse(Buffer.concat(chunks)).name })
      },
    })
    stream.end(require("fs").readFileSync("fixture-1.0.0.tgz"))
    require("assert").equal(name, "fixture")
  ' "$(npm root -g)/npm/node_modules/tar7-compat"
  echo "ok: entry events arrive synchronously"
fi

# A tarball that is cut short or does not match its integrity must fail.
head -c 2000 fixture-1.0.0.tgz > cut.tgz
mkdir c && cd c && npm init -y >/dev/null
if npm install --silent ../cut.tgz >/dev/null 2>&1; then
  echo "FAIL: a truncated tarball was installed" >&2; exit 1
fi
echo "ok: a truncated tarball is refused"
cd ..
sed -i 's#"integrity": "sha512-[A-Za-z0-9+/]\{8\}#"integrity": "sha512-AAAAAAAA#' b/package-lock.json
if (cd b && npm ci --silent --fetch-retries=0 --cache "$work/cache-bad" >/dev/null 2>&1); then
  echo "FAIL: a wrong integrity was accepted" >&2; exit 1
fi
echo "ok: a wrong integrity is refused"

# node-gyp downloads and unpacks the headers when nodedir is not set.
gyp="$(npm root -g)/npm/node_modules/node-gyp/bin/node-gyp.js"
env -u npm_config_nodedir node "$gyp" install --devdir "$work/gyp" >/dev/null 2>&1
test -f "$work/gyp/$(node -p process.versions.node)/include/node/node.h"
echo "ok: node-gyp unpacks the Node.js headers"

# Build a native addon.
mkdir addon && cd addon && npm init -y >/dev/null
npm install --silent --ignore-scripts bufferutil@4.0.8
cd node_modules/bufferutil
node "$gyp" rebuild >/dev/null 2>&1
node -e 'require("./build/Release/bufferutil.node")'
echo "ok: a native addon builds"
