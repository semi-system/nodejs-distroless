# Security Policy

## Supported versions

Only the newest build of `ghcr.io/semi-system/nodejs-distroless-<22|24>-<builder|runtime>` gets fixes. Images are rebuilt every night, so please
pull `latest` again and check whether the problem is still there.

## Reporting a vulnerability

**Please do not open a public issue, discussion or pull request for a security problem.**

Report it privately through GitHub: repository → **Security** →
[**Report a vulnerability**](https://github.com/semi-system/nodejs-distroless/security/advisories/new). Vietnamese and English are both welcome. Include:

- the image tag or, better, its digest;
- how to reproduce it, and what an attacker gains, from where;
- a proof of concept if you have one. Redact real keys, passwords and addresses.

What to expect:

- an acknowledgement within **7 days**;
- an assessment and, for a confirmed issue, a fix plan within **30 days**;
- a GitHub security advisory published together with the fix, crediting you unless you prefer otherwise.

## In scope

- a vulnerable component in a published image that has a fixed version we do not ship;
- something in an image that weakens what the README promises: a shell, a package manager, a process running as root,
  a secret or a writable path that should not be there;
- a way to publish or sign an image without passing the scan gates of the build workflow.

## Known limits

- The CVE gates block only on findings that have a known fix. A CVE without a fix does not stop a release.
- A problem in upstream software itself belongs to its makers; tell us when we ship a version they have already fixed.
