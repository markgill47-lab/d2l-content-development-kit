# D2L Content Development Kit

**[Read it here &rarr;](https://markgill47-lab.github.io/d2l-content-development-kit/)**

Build custom interactive activities for a D2L Brightspace course, with AI help,
and test them against a local emulator before anything reaches a student.

This is a published mirror of a live module used by faculty at St. Cloud State
University, put here so it can be shared and reused without a D2L login.

## What is in it

A six-part walkthrough covering the four ways to build something in D2L, a
checklist that routes you to the right one, and the tooling to build and check
it locally:

Links go to the rendered pages. Opening the `.html` files here in GitHub shows
source, not the page.

| | |
|---|---|
| [Start Here](https://markgill47-lab.github.io/d2l-content-development-kit/01-start-here.html) | The four build avenues and what each can and cannot do |
| [Determine Your Path](https://markgill47-lab.github.io/d2l-content-development-kit/02-determine-your-path.html) | Eleven questions that pick the approach for you |
| [Install the Skills](https://markgill47-lab.github.io/d2l-content-development-kit/03-install-the-skills.html) | Six skills for an AI assistant, one per job |
| [Build Locally](https://markgill47-lab.github.io/d2l-content-development-kit/04-build-locally.html) | Make it where mistakes are free |
| [Deploy](https://markgill47-lab.github.io/d2l-content-development-kit/05-deploy.html) | Get it into a course without breaking it |
| [Resources](https://markgill47-lab.github.io/d2l-content-development-kit/resources.html) | Design system, synthetic students, troubleshooting |

Downloads (`.zip`) sit beside the pages in this repo.

## Why it might be worth your time

Every rule in the kit was found by testing a real Brightspace tenant directly,
not by reading the vendor documentation, and several findings contradict that
documentation. The failures it protects against are the ones D2L does not report
&mdash; the activity looks like it worked and nothing was recorded.

**If you are not at St. Cloud State:** these were measured against one tenant.
Treat them as a strong starting point rather than fact, and measure your own.
Entries the kit has not verified are marked `verified: false`, and the lint names
them on every run.

The downloadable kit is a public build: the institution-specific evidence base is
not included, and a couple of findings are stated as the general rule rather than
the specific measurement. See the README inside the zip.

## Credit

Built by Mark Gill, St. Cloud State University.