---
name: d2l-activity-deployer
description: >-
  Use this skill to get a finished build into a D2L Brightspace course and verify
  it actually works: uploading files, creating topics, uploading and publishing
  SCORM packages, replacing files, and confirming the deployed thing truly
  initialised. Reach for it whenever someone says they want to upload, deploy,
  publish, push, or update something in D2L, or asks why an upload did not take
  effect. Covers both browser-driven automation and the manual clicks, including
  several traps that make a failed upload look like a successful one. Opens with
  a preflight gate that proves the session can actually finish an upload before
  anything is created in the course, because the capabilities it depends on can
  all fail silently: the Chrome extension may be installed but not signed in,
  the connected browser may be a different computer than the one running these
  commands, Chrome may be holding the upload behind a local-network permission
  prompt, and page JavaScript may simply be refused. Use it too when an upload
  hangs, is refused, or when localhost is unreachable from the browser.
  Supersedes the earlier version of this skill, which predates SCORM support.
---

# D2L Activity Deployer

Getting a build into D2L, and confirming it works. Verified against
`your Brightspace tenant`.

---

## Two hard rules, before anything else

- **Never rename a live topic.** D2L's rename re-serializes the page content and
  silently corrupts inline JS and SVG. Name the file its final title *before*
  deploying.
- **Never open a live topic in D2L's HTML editor.** Same corruption, same
  silence. Even opening and cancelling can do it.

Both failures look fine until a student reports the activity is blank.

---

## Preflight: prove you can finish before you start

**Create nothing in the course until every check below passes.** Not the module,
not a folder, nothing.

This ordering was bought the hard way. On 2026-08-12 the module was created
first, by API, cleanly. Only afterwards did the upload capability turn out to be
refused, which left an empty unit sitting in a live shell that a faculty member
had no way to finish or tidy. Everything in this preflight is cheap; the
half-deployment is not.

Run the checks in order and **stop at the first failure**. Each one below carries
the exact words to say, because the person waiting on you is usually faculty who
did not ask for any of this detail.

### 1. Get the browser connected — the part the user has to do themselves

Everything below drives a Chrome the extension is connected to. That is **not
necessarily the Chrome in front of the person you are helping**, and when it is
not, every later failure lies to you.

There are exactly two things the user must do by hand, both one-time, both
taking seconds once they know where to look. Neither can be done from
automation. **Walk them through these before anything else** — they are the
difference between a ten-second setup and an afternoon of misdiagnosis.

#### 1a. Sign in to the Chrome extension

**List the connected browsers first.** If none come back, the extension is
installed but **not signed in**. That is the single likeliest reason you are
stuck, and it produces no error anywhere — nothing in the console, no failed
call, just an empty list. Say this:

> I can't see your browser yet. In Chrome on the same computer you're running
> this from:
>
> 1. Click the **Claude** icon in the toolbar, top right. If you don't see it,
>    click the **puzzle-piece** icon and pick Claude from the list.
> 2. Sign in with the same account you're using here.
>
> If Claude isn't in that list at all, open a new tab, go to
> `chrome://extensions`, and check that Claude is installed and its toggle is
> **on**.

Then list again. **If more than one browser comes back, do not guess** — ask
which one, and have them name it while connecting so this never repeats. One of
them is very likely a Chrome on a different computer, and picking it silently
reproduces the failure below.

#### 1b. Prove it is the same machine

One returned browser is still only a claim. The `isLocal` flag is a guess and
has been **wrong**. Prove it with a nonce, because the whole upload route needs
the browser and this shell to share one `127.0.0.1`:

```powershell
[guid]::NewGuid().ToString() | Set-Content <stage>\_preflight-nonce.txt -NoNewline
```

```js
(await (await fetch('http://127.0.0.1:8757/_preflight-nonce.txt')).text()).trim()
```

Match, and you are on the same machine. Otherwise stop, and read which of the
two failures you have — they look nothing alike and mean different things:

- **Instant refusal** (`ERR_CONNECTION_REFUSED`, immediate `Failed to fetch`) —
  the browser is a *different computer*. Confirm it by reading the file server's
  **access log**, which records the browser's real source IP. That log names the
  machine in one look and is the fastest diagnosis available; reach for it
  before theorising about CORS, proxies, sandboxes or mixed content, all of
  which have been wrongly blamed for this. The fix is to connect to the Chrome
  on *this* machine — not to move the files. Serving on the LAN address does
  not rescue it: Chrome will load `http://<lan-ip>:8757/` as a page, but an
  HTTPS page cannot `fetch` it. Loopback is exempt from mixed-content blocking,
  which is precisely why the design depends on it.

- **A hang, with nothing in the console** — Chrome's Local Network Access gate.
  This is 1c below, and it is one click. Do not fall back to the manual route
  on a hang.

#### 1c. Click Allow on the permission dialog

Chrome gates requests from a website to anything on the user's own machine. The
fetch above **hangs** until they answer — no error, no timeout, nothing in the
console. A promise that never settles. Read the state rather than guessing:

```js
(await navigator.permissions.query({ name: 'local-network-access' })).state
```

- `prompt` — Chrome is waiting on a click no automation can make. Go to the
  script below.
- `granted` — already answered; a failure now means the *machine* is wrong
  (1b), not the permission.
- `denied` — they clicked Block at some point. They must clear it in site
  settings; nothing else will work.

**The dialog does not say "local network" anywhere.** Telling someone to look
for those words sends them hunting for something that is not on screen. This is
what actually appears, anchored under the address bar:

![The Chrome permission dialog: "<site> wants to — Access other apps and services on this device", with Allow and Block buttons](assets/local-network-prompt.png)

Say this:

> Chrome is asking your permission, just under the address bar. It says
> **"Access other apps and services on this device"** — click **Allow**.
>
> That lets the D2L page read the build files from the small server running on
> your own machine, which is how the upload works. It's specific to this one
> site, and you can undo it any time in Chrome's site settings.

If they have already dismissed it, the request is no longer pending and nothing
will reappear on its own. Have them click the icon at the **left edge of the
address bar** (sliders or lock) -> **Site settings**, set the entry to
**Allow**, then reload and re-run the nonce check.

Wording drifts between Chrome versions — the screenshot is Chrome 151. The
`Allow` / `Block` pair and the position under the address bar have been stable;
match on those rather than on the exact sentence.

### 2. The capability probe — the one that gets missed

Every automated upload path in this file depends on running JavaScript in the
page, because **no file input here is reachable any other way**: Manage Files
keeps its input in a `blank.html` iframe, the Lessons drop zone keeps its in a
shadow root inside the `smart-curriculum` iframe, and the accessibility tree
crosses neither. A ref-based upload tool has no ref to target. If page JS is
unavailable, the whole automated route is unavailable, and you want to know that
in the first ten seconds.

**Probe with the real operation, not a benign stand-in.** A trivial eval can
succeed while the operation you actually need is refused — they are judged
separately. The representative probe is the picker suppression itself, run
against Manage Files before anything exists:

```js
// If this returns, the automated route is open. If it is refused, stop.
var proto = window.HTMLInputElement.prototype;
var orig = proto.click;
proto.click = function () { if (this.type === 'file') return; return orig.apply(this, arguments); };
proto.__cdkPatched = true;
({ ok: true, realms: window.frames.length });
```

**Run it twice, in two separate calls.** Measured 2026-08-12: the first call
succeeded and a second, identically shaped call was refused minutes later in the
same session, and plain page navigation began being refused shortly after that.
One success is not proof. Two consecutive successes is the bar.

**A refusal may produce no dialog at all.** The faculty member sees nothing —
no prompt, no banner, no way to say yes. Do not tell them to "approve the
dialog"; there may never be one. Say this instead:

> Before I touch the course I need to check one thing, and it's come back
> blocked: I'm not currently allowed to run the browser step that does the
> uploading. Nothing has been created, so there's nothing to clean up. There
> are two ways forward and both are fine — I can talk you through the fix,
> which is a one-time setting, or you can click through two file pickers
> yourself and I'll do everything else.

The one-time fix is an allow rule in the project's `.claude/settings.json`.
**You cannot write this file yourself** — an agent granting itself a permission
is refused, correctly, and trying wastes a turn. Give the user the path and the
contents and let them paste it:

```json
{
  "permissions": {
    "allow": [
      "mcp__claude-in-chrome__javascript_tool",
      "mcp__claude-in-chrome__navigate"
    ]
  }
}
```

Then start a new session and re-run the probe. **Treat the probe as the
authority, never the settings file** — the rule is the documented remedy, not a
guarantee, and the only thing that proves the route is open is the probe passing
twice. If it still fails, take the manual fallback below and do not keep
retrying; retrying in new shapes is how you end up half-deployed anyway.

### 3. The local half

```powershell
pwsh harness/preflight.ps1 -Stage <your-staging-folder>
```

That script checks node, python, the CORS server on 8757, that the staging
folder holds what you think it holds, and that `lint.js` passes on it. It prints
a plain-language fix for each failure, and writes the nonce that step 1 reads
back from the browser.

**It cannot pass judgement on steps 1 and 2** — those exist only inside the
browser session, which is why they come first. Note especially that this script
reaches the file server *from this machine*, so it goes green whether or not the
browser can reach it. It has done exactly that while deployment was impossible.
Green here is not permission to upload; the nonce is.

### 4. The tenant half

Read before you write, and confirm all three:

- **The `ou` is the course you think it is.** Read the course name back and say
  it out loud to the user before creating anything.
- **The content root is what you expect**, from Manage Files' breadcrumb
  (`/content/<year>/<ou>-<course>/`). Downloads linked as siblings from a topic
  resolve against this and nothing else.
- **Nothing collides by name.** `GET /content/root/` and compare module titles;
  in Manage Files, compare file names. Shared shells are common — someone else
  may be adding material in the same course while you work, and the Confirm File
  Replace dialog is far more dangerous when a name collision is a real
  possibility rather than an impossible one.

### If preflight fails after something was already created

Say so plainly and offer to remove it. An empty module deletes cleanly:

```js
fetch('/d2l/api/le/1.96/' + ou + '/content/modules/' + moduleId, {
  method: 'DELETE', credentials: 'include',
  headers: { 'X-Csrf-Token': D2L.LP.Web.Authentication.Xsrf.GetXsrfToken() }
});
```

Read `/content/root/` back afterwards and confirm it is gone. Never delete
anything you did not create in this session, and never delete a module that has
acquired topics — ask first.

### Leaving the patch behind

The picker suppression lives in the page until that tab is **reloaded**. If you
patch and then stop — refused mid-run, user changes their mind, anything — the
tab is left in a modified state where a human's own click on a file input does
nothing. Reload it yourself, and if you cannot, tell them in one line:

> Press Ctrl+R on that D2L tab before you click anything in it.

---

## Where things go

### HTML content topics

```
/content/<year>/<ou>-<course>/
├── Your Topic Title.html        <- shells live at the content root
└── res/                         <- per-topic folder for data and assets
```

Create the topic via the **Lessons drop zone** (unit → Add Existing → drop
zone). That uploads the file *and* creates the topic, titled from the file name
with `.html` stripped. Using "Add Existing → Course File" on an already-uploaded
file keeps `.html` in the title, so avoid it for student-facing topics.

Data and asset folders go up separately through **Manage Files**.

### Manage Files lives under /lp/, not /lms/

```
https://<tenant>/d2l/lp/manageFiles/main.d2l?ou=<ou>
```

Measured Aug 2026. Both `/d2l/lms/manageFiles/main.d2l?ou=` and
`/d2l/lms/courseadmin/courseadmin.d2l?ou=` return **404** on this tenant, so the
plausible guesses all fail. From the UI it is **Course Tools → Manage Files**.

### Updating existing topics: replace the files, not the topics

The safest way to push a new version of one or more live topics is to open
Manage Files at the content root, upload all of them at once, and overwrite. The
file input is `multiple`, so one pass handles the whole set.

This is preferred because it **never touches the topic**: titles, topic ids and
the topic→file mapping all survive, which sidesteps the rename corruption above.
Verified on a six-file batch with zero duplicates and every topic still bound to
its file.

### SCORM packages

Not in Course Admin, which is why it looks missing:

```
Content -> a unit -> Add Existing -> SCORM/xAPI Object -> Bulk Upload
```

The zip must have `imsmanifest.xml` at its **root**. Use `build-scorm.ps1`,
which passes `folder\*` to `Compress-Archive` for exactly this reason and
validates that every declared file exists.

At add time D2L asks for: a grade item (defaults to Yes), **Grade Calculation
Method** (Highest Attempt by default; this is where best-of-N comes from),
version control, and embedded vs new-window player.

---

## Updating a live SCORM package

```
Add Existing -> SCORM/xAPI Object -> the package's "..." menu -> Manage Versions
```

Upload the new zip. It **stages**, and then you must click **Publish**
explicitly. D2L warns that publishing updates the asset everywhere it is
inserted and makes it the only version available to insert. Older versions stay
listed but cannot be added anywhere new.

---

## Traps that make failure look like success

### The wrong file input

There are several `input[type=file]` elements live at once, and the obvious one
is usually wrong.

- **Lessons drop zone (new topic):** hidden inside a `D2L-LABS-FILE-UPLOADER`
  custom element's **shadow root**, nested inside the `smart-curriculum` app
  iframe.
- **Manage Files:** the dialog renders inside a same-origin `blank.html` target
  iframe; the real input is `input.d2l-fileinput-input[type=file]` in there.
  Two copies exist; use the first.
- **SCORM version upload:** specifically
  `d2l-content-manage-versions` → `content-file-uploader` → `input`.

> The page behind the Manage Versions dialog **also** has a generic drop zone.
> Targeting the first `input[type=file]` you find will upload your SCORM zip as
> a plain downloadable file topic instead of a version. It reports success and
> creates a useless topic. Match on the containing custom element, not on order.

None of these are visible to a plain `document.querySelectorAll('input[type=file]')`
from the top frame. Walk into iframes and shadow roots. Click the visible
"Upload" button first, because it lazily renders the input.

### The Confirm File Replace dialog

Its checkboxes are shadow-DOM components. Ticking them from page JS silently
fails and D2L then saves the upload as `name(1).html` copies instead of
overwriting. Click the select-all checkbox and the Overwrite button by
coordinates from a screenshot.

**This dialog cannot be trusted to report its own state, by any means.** Both
ways of asking it have been measured lying:

- **Screenshots.** The renderer has hung mid-dialog and returned a garbage
  frame, and a previous miss was 16px off and looked fine at normal
  magnification.
- **Reading the checkbox back from the DOM.** Measured across three builds in
  the August 2026 pilot: `checked` reads back **independently of whether the
  file was actually replaced**. It can report unchecked on a replace that
  succeeded, and checked on one that did not.

An earlier version of this file said "reading state is safe; it is only writing
it from JS that silently fails." That was wrong, and it was the more dangerous
kind of wrong, because it told a careful person that a check was proof.

So: click select-all and Overwrite by coordinates, treat anything the dialog
says about itself as a hint at best, and **prove the replace from the file
listing afterwards** — which is the only thing here that has never lied.

Reload the listing and assert all three:

1. **No duplicates**, against `/\(\d+\)\./`. A silent `name(1).html` is one of
   the two failures this dialog produces.
2. **The size now matches your local file.** Manage Files reports the stored
   size, and the stored file is untouched by D2L, so this can be an equality
   check rather than a vague "it changed". That matters, because it catches the
   other failure this dialog produces: a replace declined outright leaves the
   *old* file in place with no duplicate anywhere to give it away, so a
   duplicate check alone passes while nothing has been replaced.
3. **The timestamp changed.** Sizes can coincide, especially on a small edit.

Matching sizes prove bytes moved. Only asserting on content — new strings
present *and* the strings they replaced absent — proves you are not looking at
a cached or half-replaced page. See "Assert on content, not just on upload"
below.

### D2L injects into your HTML when it serves it — not when it stores it

**Measured 2026-08-12.** Fetch a deployed topic over HTTP and it comes back
**exactly 7,090 bytes larger** than the file you uploaded — an identical delta
across six files ranging from 14 KB to 63 KB, so it is a fixed injected block.
A page uploaded with **zero** `<script>` tags serves **17**, plus a
**ReadSpeaker** ("Listen") toolbar and `templates.lcs.brightspace.com`.

**The stored file is untouched.** This was measured separately and it is the
part that matters: Manage Files reports every topic at its *source* size
(`01 Start Here.html` at 22.19 KB = 22,720 bytes, exactly the local file), and a
replaced zip read back byte-identical to disk, hash and all. So D2L is not
rewriting what you uploaded. It decorates HTML on the way out.

Non-HTML is not touched at all: a zip served from the content root is
byte-for-byte the file you uploaded.

What follows from the split:

- **Manage Files sizes are your sizes.** You can compare them directly to the
  local file, which is a stronger check than "it changed". Use it after a
  replace.
- **Never hash a *served* HTML topic against your source.** It cannot match.
  Assert on content instead — new strings present, replaced strings absent.
  Served non-HTML you *can* hash, and should.
- **Your build cannot stay free of external hosts, however careful you are.**
  `shared/external-cdn` exists because campus policy may block external hosts,
  and D2L injects three of its own on delivery. Keep the rule — it governs what
  *you* ship, the part you control — but do not read a clean lint run as a
  promise about what students load.

None of this broke the deploy: the readiness global still read `true` through
the shadow roots. It is a trap for *verification*, not a reason to avoid the
drop zone.

### Saving mid-upload

Clicking Save before the progress bar finishes fails with "Select at least one
file". The files stay staged, so just Save again once staging completes.

### Clicking by accessibility ref can only focus the control

Measured on the Manage Files **Upload** button: clicking it by its a11y `ref`
moved focus and did nothing else. The dialog never opened, and **the click
reported success**. A coordinate click on the same button opened it immediately.

D2L's custom elements do not all respond to a synthetic activation the way a
native `<button>` does. Refs are still the right tool for *finding* things and
for plain buttons — `Save` and `Overwrite` both worked by ref in the same
session — but a ref click is not proof the control fired.

**A coordinate click is not reliable either.** Measured 2026-08-12 on the same
Manage Files **Upload** link: an identical coordinate click opened the dialog on
one page load and, on a freshly reloaded page, only focused the link. The
screenshot afterwards showed the folder listing with the link highlighted and no
dialog. So neither ref nor coordinate is trustworthy on its own; only the
assertion is.

**A DOM `.click()` is the one that has worked every time.** Measured
2026-08-12 on the Manage Files **Upload** link, during a replace: a coordinate
click only focused it, a second coordinate click did nothing, and pressing
`Enter` while it held focus did nothing either. Calling `.click()` on the
anchor itself opened the dialog immediately. The link carries an `onclick`
handler, and a synthetic DOM activation fires it where a pointer event at the
right coordinates did not.

So the order worth trying is: **DOM `.click()` first**, coordinates second, ref
last — the reverse of what seems natural. It costs nothing to try the cheap one
first, and the same assertion tells you whether it worked.

```js
Array.from(document.querySelectorAll('a, button, [role=button]'))
  .find(e => /^upload$/i.test((e.innerText || '').trim()))?.click();
```

**Assert the state change, never the click's return value.** After clicking
anything that is supposed to open a dialog, confirm it actually opened before
continuing:

```js
// realm count jumps from 1 to 2 when the upload dialog's iframe attaches
collect(window).length            // 1 -> dialog is NOT open yet
/Confirm File Replace/i.test(document.body.innerText)
```

This is the same failure shape as everything else in this file: the action
returns fine and nothing happened.

---

## Driving uploads from automation

File bytes are fetched **browser-side** from inside the target iframe's own
realm, so a plain `python3 -m http.server` will not do: the cross-origin fetch
from the tenant fails silently without CORS headers. Run the permissive server:

```bash
python cors_server.py      # serves the current directory on 127.0.0.1:8757
```

Then, in the page:

1. Suppress the native picker, or a real OS dialog opens and blocks everything:
   ```js
   var proto = win.HTMLInputElement.prototype;
   var orig = proto.click;
   proto.click = function () { if (this.type === 'file') return; return orig.apply(this, arguments); };
   ```
2. Fetch the bytes and assign a real `File` **using the target iframe's own
   constructors**, not the top frame's:
   ```js
   var buf = await win.fetch('http://127.0.0.1:8757/build.zip').then(r => r.arrayBuffer());
   var dt = new win.DataTransfer();
   dt.items.add(new win.File([buf], 'build.zip', { type: 'application/zip' }));
   target.files = dt.files;
   target.dispatchEvent(new win.Event('change', { bubbles: true }));
   ```
3. Wait for the progress bar before clicking anything else.

Other automation notes:

- **Unit reordering:** drag events do not work. Click the unit's drag handle to
  enter keyboard-reorder mode, which exposes real ▲▼ buttons. Watch nesting:
  moving up past a unit's topics first nests INTO that unit; one more ▲ pops it
  above.
- **Coordinates go stale** across navigations and re-renders. Re-screenshot
  between steps rather than batching a long click sequence from one snapshot.

---

## The import package, for when the recipient should meet none of this

`build-course-package.ps1` produces one zip that a faculty member imports
themselves:

```
Course Admin -> Import / Export / Copy Components -> Import Components
```

No file server, no browser automation, no signed-in extension, no local-network
permission, no pickers. It runs the same lint gate, derives each page's
downloads by scanning the pages rather than by a hardcoded list, and asserts
that every file the manifest declares is actually in the zip.

This is an **alternative**, not a replacement. Prefer the automated route above
when you are the one deploying: it verifies what it did — readiness globals,
download links resolving, topic order, nothing else disturbed — and an import
cannot. Reach for the package when the person doing the deployment is not you.

Two differences worth knowing:

- **Titles come from the manifest, not the file name.** So no rename is ever
  needed, which sidesteps the rename corruption at the top of this file.
- **You cannot verify an import the way you verify an upload.** There is no
  readiness check afterwards. Prove a new package once by importing it into a
  scratch shell before it goes to anyone.

---

## Manual fallback, for when the automated route is closed

Preflight step 1 refuses, and the person in front of you wants their content
deployed today. This works, and it costs them two file pickers.

**Stage the files into two folders first**, so each picker is a Ctrl+A rather
than a judgement call. Separating them is the point: it makes it impossible to
send the zips through the drop zone, which would turn them into junk topics.

```
1-zips/     <- every download the pages link to
2-topics/   <- the .html files, already named their final topic titles
```

Then give them exactly this, one step at a time, and wait after each:

1. **Course Tools → Manage Files.** Confirm the breadcrumb reads
   `content / <year> / <ou>-<course>` before uploading. Click **Upload**, select
   everything in `1-zips`, click **Save**.
2. **Content → the unit → Add Existing → the drop zone.** Select everything in
   `2-topics` in one go. The input is `multiple`, so all of them upload together
   and each topic is titled from its file name.
3. **Do not** use *Add Existing → Course File* for a student-facing topic. It
   keeps `.html` in the title, and the fix for that is a rename, which is the
   one thing that silently destroys the page.

Zips before topics, so the download links resolve the moment the pages appear.

Then take back over. Everything after the bytes land is still yours to do and
still worth doing: assert no `name(1).zip` duplicates, check the topic order,
open the interactive topic and read its readiness global through the shadow
roots, and confirm you have not disturbed anyone else's material in the shell.

---

## Creating content through the API instead

For anything repetitive, skip the UI. Writes work with session auth:

```js
var token = D2L.LP.Web.Authentication.Xsrf.GetXsrfToken();
fetch('/d2l/api/le/1.96/' + ou + '/dropbox/folders/', {
  method: 'POST', credentials: 'include',
  headers: { 'Content-Type': 'application/json', 'X-Csrf-Token': token },
  body: JSON.stringify(payload)
});
```

Assignments, grade items, feedback and grade values were all created this way.

> **Never trust a 2xx.** Measured twice: the API returned **200** while
> discarding part of the payload. Feedback sent as the documented
> `{Content, Type}` rich-text shape stores **nothing**; the working shape is
> `{Text, Html}`. A folder `PUT` carrying `GradeItemId` returned 200 with the
> field still null. **Read back and assert after every write.**

Also note: assignment feedback and the gradebook comment are the **same field**.
Writing a grade comment destroys existing assignment feedback, byte-identical on
read-back, with no warning.

---

## Verify it actually initialised

Rendering is not initialising. A corrupted topic often still renders.

Check the verification global your build sets (`window.MY_ACTIVITY_READY`) from
inside the live topic, traversing the nested frames. For a content topic the
frames are same-origin and readable. For SCORM the package is **cross-origin**,
so you cannot reach into it: verify by observing behaviour and by checking the
gradebook instead.

**`window.frames` alone will lie to you.** The topic iframe sits inside a
**shadow root**, so a plain frame walk reports the topic as uninitialised when it
is working perfectly. This has produced a false negative twice. Recurse through
`shadowRoot` as well as `contentDocument`, and give the page a couple of seconds
— the content frame is not populated when the outer page settles.

Two further notes from a live run:

- **Do not return iframe `src` or response URLs** from an automation eval. They
  carry session tokens and the whole result gets blocked, costing a round trip.
  Return booleans and counts instead.
- **Assert on content, not just on upload.** Check that new strings are present
  *and* that the strings they replaced are absent. Matching sizes prove bytes
  moved; only the absent-old check proves you are not looking at a cached or
  half-replaced page.

And for SCORM, remember you cannot verify it from your own account at all.
Instructor preview discards every write while reporting no error. Use a student
enrollment.
