# Contributing to nodejs-distroless

Bug reports, fixes and ideas are welcome, in Vietnamese or English. Please read the
[code of conduct](https://github.com/semi-system/.github/blob/main/CODE_OF_CONDUCT.md) first. Security problems do **not** go into an issue: see [SECURITY.md](SECURITY.md).

## Reporting a bug

Use the [issue form](https://github.com/semi-system/nodejs-distroless/issues/new/choose). The exact image tag or digest and a way to reproduce the problem
help most. Everybody can read an issue: remove passwords, keys, addresses and hostnames first.

## Building and testing

```sh
docker build -f Dockerfile.builder --build-arg NODE_MAJOR=24 -t node-builder:24 .
docker build -f Dockerfile.runtime --build-arg NODE_MAJOR=24 -t node-runtime:24 .
docker run --rm -v "$PWD/scripts/test-npm.sh:/test-npm.sh:ro" node-builder:24 sh /test-npm.sh
```

The last command compares the npm of the builder with the unmodified release. Try every version that your change
touches: 22 and 24.

## What is easy to miss

- **The Node.js versions are listed twice** in `.github/workflows/build.yml`: in the `build` and the `merge` matrix.
- **npm in the builder is patched** (`scripts/fetch-npm.sh`, `scripts/tar7-compat.js`). A change there has to keep
  `scripts/test-npm.sh` passing.
- **There is no shell in the runtime image.** Tools for building belong in the builder.
- **Version bumps are automatic.** Renovate updates the pinned versions every week, so a pull request
  for one is only needed when it takes a code change as well.

## Pull requests

1. One focused change, from a branch of `main`.
2. Commit messages follow Conventional Commits (`fix:`, `feat:`, `ci:`, `docs:`).
3. The checks of the pull request pass. They build and scan, and publish nothing.
4. The description says what changes for whoever uses nodejs-distroless, and how it was tested.

What you contribute is under the [Apache License 2.0](LICENSE), like the rest.
