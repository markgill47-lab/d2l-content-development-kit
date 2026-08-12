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
on one — that habit is the actual product here.

## Start

```bash
node harness/lint/lint.js <build-folder> --avenue scorm|topic|widget|external
node harness/emulator.test.js
node harness/lint/lint.test.js
```

The faculty-facing walkthrough is in `builds/cdk/`, and is published at
https://markgill47-lab.github.io/d2l-content-development-kit/

## Deploying into a course

Two routes. Both run the same lint gate; pick by who is doing the deploying.

**You are deploying, and want it verified.** Use the `d2l-activity-deployer`
skill, gated by:

```powershell
pwsh harness/preflight.ps1 -Stage <your-staging-folder>
```

Only this route can confirm afterwards that the thing actually *initialised* —
readiness globals through the shadow roots, download links resolving, topic
order, nothing else in a shared shell disturbed. Rendering is not initialising,
and a corrupted topic still renders.

Note what preflight does **not** prove. It checks the file server from *this*
machine, and the browser is the one that has to reach it — the connected Chrome
may be a different computer, may not be signed in, or may be holding the upload
behind a local-network permission prompt that hangs with nothing in the console.
The script prints those checks; do not skip them because it said PASS.

**Someone else is deploying, and should meet none of that.** Build them a
package they import themselves:

```powershell
pwsh build-course-package.ps1
```

One zip, imported via Course Admin -> Import / Export / Copy Components. No file
server, no browser automation, no permissions to grant. Titles come from the
manifest rather than the file name, so no rename is ever needed — which matters,
because renaming a live topic silently corrupts the page.

The trade is verification: an import cannot check itself. Prove a new package
once in a scratch shell before handing it to anyone.

## Credit

Built by Mark Gill, St. Cloud State University.

## Licence

Released for reuse by other institutions. No warranty; measure your own tenant.