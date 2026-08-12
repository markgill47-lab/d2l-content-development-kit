# Response to the Pilot Report

Benjamin Pratt's pilot report (10 Aug 2026) checked against the repo as it
stands. Each finding is marked with what the code actually shows, because a
report is evidence about a build at a point in time and this repo has moved
since.

**Summary of the check:** six of seven technical findings confirmed, one not
reproduced. One finding contradicts an instruction committed to this repo on
12 Aug, and the report is right and the repo is wrong. One problem was found
that the report did not catch and that outranks most of its list.

---

## The finding the report did not make

**The kit zip is stale, and that is why none of this reaches anyone.**

`d2l-content-development-kit.zip` ships a deployer skill of 11,275 characters
with **no preflight section at all**. It predates commit `5eba5ad`, never mind
the browser-identity and local-network checks added on 12 Aug. That zip is what
the published site links to, and it is what was uploaded into the live NextEd
shell on 12 Aug.

So the currently published kit hands people a deployer skill that cannot catch
either of the two failures that cost a full afternoon that same day.

This has the same root cause as the missing `build-public-site.ps1` noted in
`DEVELOPING.md`: **the release artifacts are assembled by hand, so they drift
from source silently.** It is the report's own Section 2 thesis applied to the
kit's release process, and it should be fixed first, because until it is, every
other fix on this list stays in `D2L_Code/` and reaches nobody.

**The kit has no accessibility content, and its own palette fails.**

Searching the whole of `D2L_Code/` for `wcag|contrast|accessib|a11y` returns
only references to the *automation* accessibility tree, plus one line noting
that D2L's Quizzes gives accommodations for free. There is no guidance for
building accessible activities, and none of the 22 lint rules touch it.

Measured 12 Aug 2026: **four of sixteen common pairings in the kit's own
palette fail WCAG 2.1 AA**, with `Faint` (specified for kickers and captions —
small text) failing even the 3:1 large-text bar at 2.21 on the page background.
The CDK pages deployed to a live shell that day use these tokens.

This matters more than its position on the report's list suggests, because a
shipped palette propagates: every activity built with it inherits the failure,
and contrast is invisible to anyone who can already read the text. Details and
options are in `builds/cdk/_design-tokens.md`; the palette decision itself
belongs to whoever owns branding.

---

## Findings, checked

### 4.3 SCORM emulator blind spot — CONFIRMED, and sharper than reported

`grep -i preview D2L_Code/harness/d2l-emulator.js` returns **zero matches**. The
emulator does not model instructor preview at all.

But the knowledge is not missing — only the enforcement is. `tenant-profile.json`
carries the behaviour, measured and unambiguous:

- `previewRejectsAllWrites` — *"In preview mode EVERY SetValue is refused …
  the failures come back with error code 0, so a naive activity that only checks
  GetLastError sees no error while silently persisting nothing."*
- `instructorViewIsPreviewOnly`, `taRoleGetsPreviewMode`
- the shared-per-browser storage finding, which independently corroborates the
  report's ~4,000-character shared-ceiling observation

And there **is** a lint rule, `scorm/credit-guard`, whose `because` states the
behaviour almost exactly as the report describes it.

Its severity is `warn`.

So the real shape of this gap is: *measured, documented, statically checked, and
non-blocking, with no runtime model.* A build can pass the gate carrying a
warning nobody read, and the instructor cannot test it themselves. The report's
"highest-priority technical fix" is correct, and the fix is well-scoped —
model preview in the emulator, driven by the profile entries that already exist.

### 4.2 Routing never asks what the thing already is — CONFIRMED, still open

`02 Determine Your Path.html` has zero matches for *from scratch*, *existing
app*, *own server*, *server-side*, or equivalent — after the chooser rework in
`c6c0bb3`. The proposed single upfront question is small and would have caught
the Streamlit case on the first pass.

### 4.1 The Confirm File Replace dialog — CONFIRMED, and it contradicts this repo

`d2l-activity-deployer/SKILL.md` currently instructs the opposite of what the
report measured:

> *"Reading state is safe; it is only writing it from JS that silently fails."*

The report found the checkbox **also reads back wrong**, independent of whether
the replace actually happened, and that the only trustworthy check is the
resulting file listing: size and timestamp changed, no duplicate alongside.

There was no evidence on the repo's side. That instruction was inherited from an
earlier session's notes; the report's is measured across three builds. The
12 Aug deployment never exercised the dialog at all, because the content root
was empty.

**FIXED, 12 Aug.** The skill now states that neither a screenshot nor a DOM
read can be trusted here, and moves the proof to the file listing afterwards.
It asserts three things rather than one, because the report's own reasoning
implies a second failure the old duplicate-check could not see: a replace
declined outright leaves the *old* file in place with no duplicate anywhere, so
`dupeCount === 0` passes while nothing was replaced. Size and timestamp changes
close that hole.

### 4.1 Drop zone creates one topic per file — PARTLY

Not quite "undocumented anywhere". `d2l-activity-deployer/SKILL.md` does say
data and asset folders go up separately through Manage Files. But it says it as
a placement note under "Where things go" — it never states the *consequence*
(drop several files together and you get several topics), and it is not framed
as the default instruction.

More to the point: `d2l-content-topic/SKILL.md`, the skill somebody actually
builds with, says nothing about it at all. The substantive complaint stands.

### 4.1 Missing reference folder — NOT REPRODUCED

The deployer skill inside the kit zip contains no `references/` mention, and the
skill directory holds only `SKILL.md`. This may have been a different build. The
staleness above is the measured documentation defect; this one should not be
actioned without a reproduction.

### 4.5 Branding: some colours are content, not decoration — CONFIRMED, undocumented

Zero matches in `_design-tokens.md` or `_design-kit-readme.md` for the rule. The
judgment call is a good one — a computed photon wavelength really is a specific
visible colour, and a spectrum gradient has to stay accurate — and it will be
made wrong by the next person doing a rebrand, because nothing records it.

### Section 2: instructor vs. intermediary — CONFIRMED unanswered

Zero matches anywhere in `skills/`, `docs/`, or `README.md`. The kit implicitly
assumes the more technical reading and never says so.

This is now materially easier to answer than when the report was written:
`build-course-package.ps1` (12 Aug) is exactly the intermediary-builds /
instructor-imports split, made concrete. The answer can be *both*, with the
routes named — which is what `D2L_Code/README.md` now does for deployment.

### Section 3: interactive over graded SCORM — a strategy call, and the repo agrees

Not a defect, so not "confirmed" as such. Worth noting the repo corroborates the
asymmetry: **9 of the 22 lint rules are SCORM-specific.** The avenue carrying
the most machinery is the one the report argues should be the exception path.
That is not itself an argument against SCORM, but it does show where effort has
gone historically versus where the report says value is.

---

## Where this changes the response, rather than just agreeing

The report's central claim — nearly every real defect fails silently — is right,
and the 12 Aug deployment added two more instances from *outside* the kit's own
code: a browser paired to a different machine, and a Chrome permission that
makes `fetch` hang forever with nothing in the console.

That extends the conclusion in a direction the report does not take. If the
failure modes are silent, then **documenting them is not sufficient, because
prose is itself a silent control** — nobody reads a traps section at 4pm on the
third attempt. The measured silent failures need to be executable gates.

The cheapest possible demonstration of this is already in the repo:
`scorm/credit-guard` and `scorm/suspend-data-cap` both describe measured,
silent, data-losing behaviour, and both are severity `warn`. Promoting the rules
that encode *measured silent failures* from `warn` to `error` is a small change
that converts prose into enforcement, which is precisely what Section 2 asks
for.

---

## Suggested order

1. **A build script for the release artifacts** (kit zip, and the missing
   `build-public-site.ps1`). Until this exists, no fix below reaches a user.
2. **Promote measured-silent-failure lint rules from `warn` to `error`.** Small,
   and it is Section 2's principle applied to the one place already capable of
   enforcing it.
3. **Model preview mode in the emulator** — the report's top technical fix, and
   the profile entries it needs are already written.
4. **Add the origin question to the router** (4.2) — cheapest high-value fix.
5. ~~Correct the replace-dialog instruction (4.1)~~ — **done 12 Aug.**
6. **Write down the audience answer and the branding rule** — both are decisions
   that exist only in people's heads right now.

## Already actioned from this report

- **Replace-dialog trust (4.1)** — corrected in the deployer skill; see above.
- **Browser setup (not in the report, found 12 Aug)** — the deployer skill's
  step 1 is now a walkthrough covering extension sign-in and the Chrome
  permission dialog, with a screenshot. This is Section 2's principle applied:
  the setup a non-technical user is most likely to fail is now guided rather
  than diagnosed after the fact.
- **Instructor vs. intermediary (Section 2)** — partly answered.
  `build-course-package.ps1` gives the intermediary-builds / instructor-imports
  split a concrete form, and `D2L_Code/README.md` now names both deploy routes
  and says which is for whom. The explicit written policy is still owed.
