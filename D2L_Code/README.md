# D2L Content Development Kit

Build custom interactive activities for a D2L Brightspace course, with AI help,
and test them against a local emulator before anything goes near a live course.

This is the **public** build. It contains the four build avenues, six skills, the
SCORM run-time emulator, and the lint that gates a deploy.

## What is not in here, and why

The kit was developed by measuring one institution's Brightspace tenant directly
rather than trusting vendor documentation. That evidence base (`probes/`) is
**not** included in the public build, and two findings in
`harness/tenant-profile.json` have been replaced with the general rule they
teach rather than the specific measurement.

The reason is narrow: some of those measurements describe authorization
behaviour on a live university system. The rules they produced are useful to
everyone. The findings themselves are the originating institution's to disclose,
privately, to its own IT.

**What this means for you:** entries in `harness/tenant-profile.json` are a
starting point, not gospel for your tenant. Several are marked
`verified: false`, and the lint names them on every run. Measure before you rely
on one â€” that habit is the actual product here.

## Start

```bash
node harness/lint/lint.js <build-folder> --avenue scorm|topic|widget|external
node harness/emulator.test.js
node harness/lint/lint.test.js
```

The faculty-facing walkthrough is in `builds/cdk/`, and is published at
https://markgill47-lab.github.io/d2l-content-development-kit/

## Credit

Built by Mark Gill, St. Cloud State University.

## Licence

Released for reuse by other institutions. No warranty; measure your own tenant.