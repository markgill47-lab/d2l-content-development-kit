/* Regression suite for the chooser's routing.
   The page must stay self-contained (no external script files), so this test
   lifts OUT, derive(), decide() and caveatsFor() out of the HTML and exercises
   them directly. If the extraction stops matching, that is a real signal: the
   shape of the page changed and the routing needs re-checking by hand. */

'use strict';

const fs = require('fs');
const path = require('path');

const HTML = path.join(__dirname, '02 Determine Your Path.html');
const src = fs.readFileSync(HTML, 'utf8');

function lift(pattern, what) {
  const m = src.match(pattern);
  if (!m) {
    console.error(`Could not find ${what} in the page. Extraction is stale.`);
    process.exit(2);
  }
  return m[0];
}

const OUT_SRC     = lift(/var OUT = \{[\s\S]*?\n  \};/, 'the OUT table');
const DERIVE_SRC  = lift(/function derive\(a, res\) \{[\s\S]*?\n  \}/, 'derive()');
const DECIDE_SRC  = lift(/function decide\(a, ov, res\) \{[\s\S]*?\n  \}/, 'decide()');
const CAVEATS_SRC = lift(/function caveatsFor\(a, ov, res\) \{[\s\S]*?\n  \}/, 'caveatsFor()');

const OUT = new Function(`${OUT_SRC} return OUT;`)();
const decide = new Function('OUT', `${DERIVE_SRC}\n${DECIDE_SRC}\nreturn decide;`)(OUT);
const caveatsFor = new Function(`${DERIVE_SRC}\n${CAVEATS_SRC}\nreturn caveatsFor;`)();

/* Outcomes come back as the real objects, so name them by identity. */
const NAME = new Map(Object.keys(OUT).map(k => [OUT[k], k]));
const nameOf = o => NAME.get(o) || '(unknown object)';

/* Which outcomes are collisions awaiting a decision, and what resolves them.
   Held here on purpose: if the page renames a resolution value, this list
   stops matching and the suite fails rather than quietly testing nothing. */
const TRADES = {
  tradeWidgetGrade: { key: 'widgetGrade', vals: ['grade', 'presence', 'both'] },
  tradeGradeRole:   { key: 'gradeRole',   vals: ['grade', 'person', 'both'] }
};
const isTrade = o => Object.prototype.hasOwnProperty.call(TRADES, nameOf(o));
const AVENUES = ['widget', 'scorm', 'topic', 'external', 'pairWidgetScorm', 'pairScormTopic'];

let pass = 0, fail = 0;
function check(name, got, want) {
  if (got === want) { pass++; console.log(`  ok   ${name}`); }
  else { fail++; console.log(`  FAIL ${name}  <- got "${got}", wanted "${want}"`); }
}
function ok(name, cond, detail) {
  if (cond) { pass++; console.log(`  ok   ${name}`); }
  else { fail++; console.log(`  FAIL ${name}${detail ? '  <- ' + detail : ''}`); }
}

/* A complete, unremarkable answer set: an activity, ungraded, one sitting,
   anonymous, nothing hidden. Every test overlays onto this. */
const BASE = {
  kind: 'activity', quiz: 'no', placement: 'destination', grading: 'none',
  highStakes: 'no', sitting: 'one', identity: 'none', hidden: 'no',
  revisedOften: 'no', needsDeps: 'no'
};
const A = extra => Object.assign({}, BASE, extra);
const SKIP = { native: true, highstakes: true };   // silence the advice gates

console.log('\n== the trade-off resolvers are what changed, so start there ==');
check('homepage presence plus a self-posting score is a choice, not a wall',
  nameOf(decide(A({ placement: 'homepage', grading: 'auto' }), SKIP, {})), 'tradeWidgetGrade');
check('choosing the record drops the homepage presence',
  nameOf(decide(A({ placement: 'homepage', grading: 'auto' }), SKIP, { widgetGrade: 'grade' })), 'scorm');
check('choosing presence drops the record',
  nameOf(decide(A({ placement: 'homepage', grading: 'auto' }), SKIP, { widgetGrade: 'presence' })), 'widget');
check('choosing both produces the two-piece plan',
  nameOf(decide(A({ placement: 'homepage', grading: 'auto' }), SKIP, { widgetGrade: 'both' })), 'pairWidgetScorm');

check('a score plus knowing the student is a choice, not a wall',
  nameOf(decide(A({ grading: 'auto', identity: 'person' }), SKIP, {})), 'tradeGradeRole');
check('choosing the record drops knowing the student',
  nameOf(decide(A({ grading: 'auto', identity: 'person' }), SKIP, { gradeRole: 'grade' })), 'scorm');
check('choosing the student drops the record',
  nameOf(decide(A({ grading: 'auto', identity: 'person' }), SKIP, { gradeRole: 'person' })), 'topic');
check('choosing both produces the two-piece plan',
  nameOf(decide(A({ grading: 'auto', identity: 'person' }), SKIP, { gradeRole: 'both' })), 'pairScormTopic');

/* Hidden material used to force a fork. It is not a fork: it is a second,
   small piece beside whatever the answer turns out to be. */
check('hidden material does not derail the routing',
  nameOf(decide(A({ hidden: 'yes' }), SKIP, {})), 'topic');
check('hidden material in a standing panel needs nothing extra',
  nameOf(decide(A({ kind: 'standing', hidden: 'yes' }), SKIP, {})), 'widget');
check('a destination with hidden material is told to build the second piece',
  caveatsFor(A({ hidden: 'yes' }), {}, {}).length, 1);
check('a widget holding it needs no second piece',
  caveatsFor(A({ kind: 'standing', hidden: 'yes' }), {}, {}).length, 0);

console.log('\n== cross-device resume is a record, exactly like a score ==');
check('resume alone routes to scorm',
  nameOf(decide(A({ sitting: 'resume' }), SKIP, {})), 'scorm');
check('resume collides with homepage presence',
  nameOf(decide(A({ placement: 'homepage', sitting: 'resume' }), SKIP, {})), 'tradeWidgetGrade');
check('resume collides with knowing the student',
  nameOf(decide(A({ sitting: 'resume', identity: 'person' }), SKIP, {})), 'tradeGradeRole');

/* The old page hard-coded "you asked for a gradebook score" into both conflict
   panels, so anyone who reached one by another route was told they had asked
   for something they had explicitly declined. */
console.log('\n== a collision must describe the answers actually given ==');
ok('widget/record lead names the score when the score was asked for',
  /gradebook/.test(OUT.tradeWidgetGrade.leadFor(A({ placement: 'homepage', grading: 'auto' }))),
  'lead did not mention the gradebook');
ok('widget/record lead does NOT claim a gradebook score when only resume was asked for',
  !/also a score that posts itself/.test(
    OUT.tradeWidgetGrade.leadFor(A({ placement: 'homepage', grading: 'none', sitting: 'resume' }))),
  'lead claimed a gradebook score the person declined');
ok('widget/record lead names cross-device resume when that is the real need',
  /one computer to another/.test(
    OUT.tradeWidgetGrade.leadFor(A({ placement: 'homepage', grading: 'none', sitting: 'resume' }))),
  'lead did not describe the resume need');
ok('grade/role lead names the role when only the role was asked for',
  /instructors and TAs/.test(OUT.tradeGradeRole.leadFor(A({ grading: 'auto', identity: 'role' }))),
  'lead did not describe the role need');
ok('grade/role lead does NOT claim identity when only the role was asked for',
  !/which student/.test(OUT.tradeGradeRole.leadFor(A({ grading: 'auto', identity: 'role' }))),
  'lead claimed it needs the individual student when it does not');
ok('grade/role lead names the individual when the individual was asked for',
  /which student/.test(OUT.tradeGradeRole.leadFor(A({ grading: 'auto', identity: 'person' }))),
  'lead did not mention knowing which student');

console.log('\n== advice still comes first, and is still overridable ==');
check('a quiz underneath is raised before any avenue',
  nameOf(decide(A({ quiz: 'yes', grading: 'auto' }), {}, {})), 'native');
check('high stakes is raised before any avenue',
  nameOf(decide(A({ highStakes: 'yes', grading: 'auto' }), {}, {})), 'highstakes');
check('overriding native lets routing continue',
  nameOf(decide(A({ quiz: 'yes', grading: 'auto' }), { native: true }, {})), 'scorm');
check('overriding high stakes lets routing continue',
  nameOf(decide(A({ placement: 'homepage', highStakes: 'yes' }), { highstakes: true }, {})), 'widget');
check('one override does not silence the other',
  nameOf(decide(A({ quiz: 'yes', highStakes: 'yes' }), { native: true }, {})), 'highstakes');

console.log('\n== the four plain avenues ==');
check('standing part of the course -> widget',
  nameOf(decide(A({ kind: 'standing' }), SKIP, {})), 'widget');
check('a self-posting score -> scorm',
  nameOf(decide(A({ grading: 'auto' }), SKIP, {})), 'scorm');
check('knowing the individual -> topic',
  nameOf(decide(A({ identity: 'person' }), SKIP, {})), 'topic');
check('staff seeing more -> topic',
  nameOf(decide(A({ identity: 'role' }), SKIP, {})), 'topic');
check('frequent revision -> external',
  nameOf(decide(A({ revisedOften: 'yes' }), SKIP, {})), 'external');
check('a fetched dependency -> external',
  nameOf(decide(A({ needsDeps: 'yes' }), SKIP, {})), 'external');
check('nothing special -> topic is the default',
  nameOf(decide(A({}), SKIP, {})), 'topic');
check('reference material with no other need -> topic',
  nameOf(decide({ kind: 'reference', identity: 'none', hidden: 'no',
                  revisedOften: 'no', needsDeps: 'no' }, SKIP, {})), 'topic');
check('reference material that changes weekly -> external',
  nameOf(decide({ kind: 'reference', identity: 'none', hidden: 'no',
                  revisedOften: 'yes', needsDeps: 'no' }, SKIP, {})), 'external');
check('manual marking is not a record the platform has to keep',
  nameOf(decide(A({ grading: 'manual' }), SKIP, {})), 'topic');

console.log('\n== it does not guess early ==');
check('nothing answered', nameOf(decide({}, {}, {})), 'idle');
check('kind alone is not enough', nameOf(decide({ kind: 'activity' }, SKIP, {})), 'idle');
check('placement questions still outstanding',
  nameOf(decide({ kind: 'activity', quiz: 'no', grading: 'none', sitting: 'one' }, SKIP, {})), 'idle');
check('the last two are genuinely required when nothing else decides',
  nameOf(decide({ kind: 'reference', identity: 'none', hidden: 'no' }, SKIP, {})), 'idle');

console.log('\n== caveats are carried forward ==');
check('native override produces a caveat',
  caveatsFor({ quiz: 'yes' }, { native: true }, {}).length, 1);
check('high stakes override produces a caveat',
  caveatsFor({ highStakes: 'yes' }, { highstakes: true }, {}).length, 1);
check('no override, no caveat',
  caveatsFor({ quiz: 'yes', highStakes: 'yes' }, {}, {}).length, 0);
check('caveat needs the answer too, not just the flag',
  caveatsFor({ quiz: 'no' }, { native: true }, {}).length, 0);
check('a destination holding hidden material is told to build it separately',
  caveatsFor({ kind: 'activity', hidden: 'yes' }, {}, {}).length, 1);
check('a homepage activity can hold it itself, so no second piece',
  caveatsFor({ kind: 'activity', placement: 'homepage', hidden: 'yes' }, {}, {}).length, 0);
check('a standing panel on the individual warns about what it measures',
  caveatsFor({ kind: 'standing', identity: 'person' }, {}, {}).length, 1);
check('but not when it is a graded activity instead',
  caveatsFor({ kind: 'activity', identity: 'person', grading: 'auto' }, {}, {}).length, 0);
check('and not without the individual',
  caveatsFor({ kind: 'standing', identity: 'none' }, {}, {}).length, 0);
check('a widget on the individual warns once, and does not ask for a second piece',
  caveatsFor({ kind: 'standing', identity: 'person', hidden: 'yes' }, {}, {}).length, 1);

/* ------------------------------------------------------------------ *
 * The point of the rework: every answerable combination has to lead
 * somewhere. The previous version dead-ended on more than half of them.
 * ------------------------------------------------------------------ */

console.log('\n== exhaustive: no combination dead-ends ==');

function combos() {
  const out = [];
  for (const kind of ['activity', 'standing', 'reference']) {
    const isAct = kind === 'activity';
    for (const quiz of isAct ? ['yes', 'no'] : [undefined]) {
     for (const placement of isAct ? ['destination', 'homepage'] : [undefined]) {
      for (const grading of isAct ? ['auto', 'manual', 'none'] : [undefined]) {
        const stakesOpts = (grading === 'auto' || grading === 'manual') ? ['yes', 'no'] : [undefined];
        for (const highStakes of stakesOpts) {
          for (const sitting of isAct ? ['one', 'resume'] : [undefined]) {
            for (const identity of ['person', 'role', 'none']) {
              for (const hidden of ['yes', 'no']) {
                for (const revisedOften of ['yes', 'no']) {
                  for (const needsDeps of ['yes', 'no']) {
                    const a = { kind, identity, hidden, revisedOften, needsDeps };
                    if (quiz !== undefined) a.quiz = quiz;
                    if (placement !== undefined) a.placement = placement;
                    if (grading !== undefined) a.grading = grading;
                    if (highStakes !== undefined) a.highStakes = highStakes;
                    if (sitting !== undefined) a.sitting = sitting;
                    out.push(a);
                  }
                }
              }
            }
          }
        }
       }
      }
    }
  }
  return out;
}

/* Follow every branch of every collision. A path is good when it ends on a
   real avenue; the depth cap catches a resolution that routes in a circle. */
function terminates(a, res, depth) {
  const o = decide(a, SKIP, res);
  const n = nameOf(o);
  if (AVENUES.indexOf(n) !== -1) return true;
  if (!isTrade(o)) return false;                 // idle, or advice with SKIP on: a dead end
  if (depth === 0) return false;
  const t = TRADES[n];
  return t.vals.every(v => {
    const next = Object.assign({}, res);
    next[t.key] = v;
    return terminates(a, next, depth - 1);
  });
}

const all = combos();
const dead = [];
const stuck = [];
const tally = {};

all.forEach(a => {
  const n = nameOf(decide(a, SKIP, {}));
  tally[n] = (tally[n] || 0) + 1;
  if (n === 'idle') dead.push(a);
  if (!terminates(a, {}, 3)) stuck.push(a);
});

ok(`all ${all.length} complete answer sets produce an outcome`,
  dead.length === 0, `${dead.length} returned idle, e.g. ${JSON.stringify(dead[0])}`);
ok('every collision resolves to an avenue down every branch',
  stuck.length === 0, `${stuck.length} did not, e.g. ${JSON.stringify(stuck[0])}`);

Object.keys(TRADES).forEach(t => {
  ok(`${t} is reachable at all`, tally[t] > 0,
    'no answer set produces it, so the collision it describes cannot be expressed');
});
AVENUES.forEach(v => {
  const viaTrade = all.some(a => Object.keys(TRADES).some(t =>
    TRADES[t].vals.some(x => nameOf(decide(a, SKIP, { [TRADES[t].key]: x })) === v)));
  ok(`${v} is reachable at all`, tally[v] > 0 || viaTrade, 'nothing routes there');
});

console.log('\n  where the answer space lands:');
Object.keys(tally).sort((x, y) => tally[y] - tally[x]).forEach(k => {
  console.log(`    ${String(tally[k]).padStart(4)}  ${k}`);
});

/* Every outcome the router can return has to be presentable: the renderer
   reads .lead or .leadFor, and .get/.cost or .plan or .choices. */
console.log('\n== every reachable outcome is renderable ==');
const reached = new Set();
all.forEach(a => {
  reached.add(nameOf(decide(a, SKIP, {})));
  reached.add(nameOf(decide(a, {}, {})));
  Object.keys(TRADES).forEach(t => {
    TRADES[t].vals.forEach(v => reached.add(nameOf(decide(a, SKIP, { [TRADES[t].key]: v }))));
  });
});
reached.delete('idle');
reached.forEach(n => {
  const o = OUT[n];
  ok(`${n} has a lead`, !!(o.lead || o.leadFor));
  ok(`${n} has body content`, !!(o.get || o.plan || o.choices));
});
Object.keys(TRADES).forEach(n => {
  const o = OUT[n];
  ok(`${n} offers every resolution the router understands`,
    !!o.choices && o.choices.length === TRADES[n].vals.length &&
    o.choices.every((c, i) => c[0] === TRADES[n].vals[i]) &&
    o.resolveKey === TRADES[n].key,
    'the page and this suite disagree about the resolution values');
});

console.log('\n' + (fail === 0 ? 'ALL PASS' : fail + ' FAILED') + `  (${pass} passed)\n`);
process.exit(fail === 0 ? 0 : 1);
