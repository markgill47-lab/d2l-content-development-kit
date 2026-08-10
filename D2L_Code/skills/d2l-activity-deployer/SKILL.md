---
name: d2l-activity-deployer
description: >-
  Use this skill to get a finished build into a D2L Brightspace course and verify
  it actually works: uploading files, creating topics, uploading and publishing
  SCORM packages, replacing files, and confirming the deployed thing truly
  initialised. Reach for it whenever someone says they want to upload, deploy,
  publish, push, or update something in D2L, or asks why an upload did not take
  effect. Covers both browser-driven automation and the manual clicks, including
  several traps that make a failed upload look like a successful one. Supersedes
  the earlier version of this skill, which predates SCORM support.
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

**Confirm the ticks by reading the DOM, not by looking.** Screenshots are not
trustworthy here: the renderer has hung mid-dialog and returned a garbage frame,
and a previous miss was 16px off and looked fine at normal magnification. Walk
every realm and shadow root collecting `input[type=checkbox]` where `checked` is
true, and print the row text next to each. You want select-all plus exactly the
files you intended, by name, before clicking Overwrite:

```js
// inside the traversal, for each checked box
found.push({ text: rowText(n) });   // -> "01 Start Here.html19.28 KBWeb Page..."
```

Reading state is safe; it is only *writing* it from JS that silently fails.

Afterwards, reload the file list and assert `dupeCount === 0` against
`/\(\d+\)\./` — a silent `name(1).html` is the failure this dialog produces.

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
