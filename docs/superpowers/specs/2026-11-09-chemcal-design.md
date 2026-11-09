# ChemCal — Design Specification

**Date:** 2026-11-09
**Status:** Approved for planning
**Platform:** Android (APK), built from Windows with Flutter/Dart

---

## 1. Purpose

ChemCal is an offline Android calculation tool for **practising chemical
engineers**. It exists so that a working engineer can carry their own
calculation methods on their phone, run them on real plant numbers, and
show a defensible result — with units checked and measurement
uncertainty carried through.

Success means three things:

1. The engineer trusts the numbers enough to use them in real work.
2. Unit mistakes are caught by the app, not discovered downstream.
3. A formula built once can be sent to a colleague and used by them in
   under a minute.

### Non-goals

- No accounts, no cloud sync, no telemetry, no network access at all.
- No iOS build in v1 (the codebase stays capable; only the build host blocks it).
- No app-store distribution in v1.
- Not a process simulator. ChemCal evaluates formulas; it does not
  converge flowsheets.

---

## 2. What the user gets

| Capability | Description |
|---|---|
| Custom formulas | Author an equation with named variables, units and uncertainties; save it as a reusable calculator card. |
| Chemical species | Parse formulas like `Ca(OH)2` or `CuSO4·5H2O` for molar mass, composition, and mole/mass conversion. |
| Linked engine | A variable in an equation can come from a species: `m = n * MW("H2SO4")`. |
| Uncertainty | Every result reports value ± standard uncertainty, propagated through the whole calculation. |
| Unit safety | Dimensional analysis rejects `kg + m` at author time and converts units automatically at run time. |
| Solve for any variable | Any variable in a formula can be the unknown; the engine inverts numerically when needed. |
| Module catalogue | Four packs of built-in formulas ship dormant; a formula appears in the user's list only when they add it. |
| Share and import | Send a formula as a `.chemcal` file or a `chemcal://` link via WhatsApp or Gmail; recipient previews and adds in one tap. |
| History | Every run is saved with inputs, units, uncertainties and result, and can be re-opened. |

---

## 3. Architecture

Four layers, each independently testable, with dependencies pointing
only downward:

```
┌─────────────────────────────────────────────┐
│  UI          Flutter widgets, Material 3    │
├─────────────────────────────────────────────┤
│  App         state, use cases, share/import │
├─────────────────────────────────────────────┤
│  Data        Drift/SQLite, bundled assets   │
├─────────────────────────────────────────────┤
│  Engine      pure Dart, zero Flutter deps   │
└─────────────────────────────────────────────┘
```

The **engine is a pure Dart package with no Flutter dependency**. It can
be tested on the command line in milliseconds without an emulator, which
is what makes exhaustive numerical testing practical. This boundary is
the single most important structural decision in the project.

### Package layout

```
chemcal/
├── packages/
│   ├── chemcal_engine/      pure Dart: quantities, units, parser, eval
│   └── chemcal_catalogue/   pure Dart: the four formula packs + data
└── app/                     Flutter application
```

---

## 4. Engine design

### 4.1 Quantity

The one value type everything flows through:

```dart
class Quantity {
  final double value;          // magnitude in SI base units
  final Dimension dimension;   // exponent vector
  final Gradient gradient;     // d(value)/d(each independent input)
  final Unit? displayUnit;     // presentation only
}
```

Values are **always stored in SI base units internally**. Display units
exist only at the edges. This removes an entire class of bug where a
number's unit depends on where it came from.

**Arithmetic uses IEEE-754 doubles, not decimal.** This was an explicit
decision: atomic-weight uncertainty is of order 1 part in 10^4, while
double rounding error is of order 1 part in 10^16. The uncertainty being
tracked is roughly a trillion times larger than float error, so decimal
arithmetic would add cost and complexity while improving nothing
observable. Summation of molar masses uses Neumaier compensated
summation to keep even that error at the theoretical floor.

### 4.2 Dimension

Seven SI base exponents — mass, length, time, amount, temperature,
current, luminous intensity — each stored as an integer in half-units
(the stored value is twice the exponent). Half-units exist to support
square roots, which appear in correlations such as orifice and weir
equations. Fractional powers such as `Re^0.8` appear only on
dimensionless groups, where the dimension is zero and the exponent is
unconstrained; applying a non-representable power to a dimensional
quantity raises an explicit error naming the offending term.

**Temperature is affine and is handled separately.** A unit carries both
a factor and an offset. Absolute temperatures convert to kelvin on entry;
temperature *differences* use delta units (ΔK, Δ°C, Δ°F). Mixing them is
rejected, at two points:

- *When a formula is written*, every temperature-valued sub-expression is
  classed as absolute or difference: absolute − absolute is a difference,
  absolute ± difference is absolute, difference − absolute is an error,
  and absolute + absolute is left undecided because `(T1 + T2) / 2` is a
  legitimate mean. An equation whose sides disagree is refused.
- *When values cross the solve boundary*, a difference variable refuses
  °C/°F and an absolute variable refuses Δ units, for inputs and for the
  output unit alike. Plain K is treated as absolute; a difference must be
  declared in a Δ unit.

This is the most common source of silent error in engineering calculators
and is handled explicitly rather than hoped away.

### 4.3 Uncertainty propagation

Propagation uses **forward-mode automatic differentiation**, not
per-operation error rules. Each `Quantity` carries a sparse gradient map
from independent input id to partial derivative. The combined standard
uncertainty follows the GUM first-order expression:

```
u_c(y)^2 = SUM_i ( dy/dx_i )^2 * u(x_i)^2
```

The reason for AD rather than simple per-operation rules is
correctness under repeated variables. Naive rules compute `x*x` as if
the two factors were independent and understate the uncertainty by a
factor of sqrt(2); AD gives the correct `d(x^2)/dx = 2x`. The same issue
affects every formula where a variable appears more than once, which in
engineering is most of them.

**Documented limitation:** inputs are assumed mutually independent.
Correlated inputs are not modelled in v1. The limitation is stated in
the app's own help text, not just here.

### 4.4 Chemical formula parser

Recursive-descent parser over this grammar:

```
Formula  := Hydrate ('·' Hydrate)*
Hydrate  := Count? Group+
Group    := (Element | '(' Formula ')' | '[' Formula ']') Count?
Element  := uppercase lowercase?
Count    := digits
```

Supports nested groups, hydrate notation (`·`, `.` or `*` as separator),
leading hydrate multipliers (`CuSO4·5H2O`), and charges (`SO4^2-`,
`Na+`, `OH-`). A charge written directly after digits (`Fe3+`, `SO42-`,
`NH4+`) is refused as ambiguous — it could be a count or a charge — with
both unambiguous spellings suggested. An empty hydrate segment
(`CuSO4·5`) is refused. Unknown element symbols produce an error naming
the symbol and its position. The molar mass of an ion includes the mass
of the electrons gained or lost (CODATA 2022).

**Element data** is the current CIAAW table of standard atomic weights
(the 2021 report with the 2024 revisions for Gd, Lu and Zr), generated
from the source into a committed CSV and cited in the generated code.
Fourteen elements are published as intervals (H, Li, B, C, N, O, Mg, Si,
S, Cl, Ar, Br, Tl, Pb). They use the CIAAW conventional value, with an
uncertainty reaching the *farther* end of the interval: conventional
values are rounded and some (O, Tl) sit just outside their own interval,
so half the width would not cover every natural material. The resulting
± figures are conservative; lead, whose isotopic composition varies by
source, carries ±1.06 g/mol. Elements with no stable nuclide use the longest-lived
isotope mass, flagged in the UI so the user knows the value is
conventional rather than measured.

Molar mass aggregates counts per element *before* propagating
uncertainty. Computing `H2O` as two independent hydrogen contributions
rather than one doubled contribution would understate the uncertainty;
aggregation prevents this.

### 4.5 Expression language

A Pratt parser produces an AST; the evaluator walks it with `Quantity`
semantics so unit checking and uncertainty propagation happen as a side
effect of ordinary evaluation.

- **Operators:** `+ - * / ^`, unary minus, parentheses.
- **Functions:** `sqrt exp ln log10 abs min max floor ceil round`,
  trigonometric and inverse trigonometric (arguments dimensionless or
  angular), hyperbolic.
- **Chemistry functions:** `MW("formula")`, `massFrac("formula","El")`,
  `atomCount("formula","El")`.
- **Unit functions:** `inUnit(q, "unit")` gives the plain number a
  quantity has in a unit, and `fromUnit(x, "unit")` is its inverse. They
  let an empirical correlation be written exactly as published in °C,
  mmHg or psi — Antoine is
  `log10(inUnit(P, "mmHg")) = A - B / (C + inUnit(T, "°C"))` — which is
  otherwise impossible because the engine works in kelvin.
- **Constants:** CODATA 2022 — `R`, `N_A`, `k_B`, `F`, `sigma_SB`, `g0`,
  `pi`, `e`. Constants that are exact by SI definition carry zero
  uncertainty, which the engine represents honestly rather than
  inventing a tolerance.

**Solving for any variable.** A formula is stored as `lhs = rhs`. When
the requested unknown appears exactly once and can be isolated
symbolically, the engine does so. Otherwise it brackets and solves
numerically with Brent's method. Implicit formulas such as
Colebrook–White are therefore first-class rather than special cases.
Uncertainty through a numeric solve uses the implicit function theorem,
`dx/dy = -(df/dy)/(df/dx)`, with both partials supplied by the same AD
machinery.

**Every answer is substituted back.** An isolated answer is checked in
the original equation (squaring away a square root also "solves"
`sqrt(x) = -2`); if it fails, or the rearrangement cannot be evaluated
(the cube root of a negative number through a fractional power), the
numeric solver takes over. A numeric candidate is accepted only when the
residual is negligible against the size of the terms or against the
residual at the bracket ends, so a sign change across a pole is never
reported as a root; the solver moves on to the next bracket instead.
When a rearrangement passes through an even power, the principal root is
returned with a note that another solution may exist, unless a starting
value is available, in which case the solver searches near it.

**Evaluation is sandboxed by construction.** The language has no loops,
no I/O, no assignment and no recursion, so an imported formula cannot do
anything but arithmetic. AST depth and node count are capped *during parsing*,
the token count is capped before parsing, and the solver has a hard
iteration limit, so a hostile or malformed import can neither hang the
app nor overflow its stack.

---

## 5. Catalogue

Four packs ship with the app as read-only bundled data. **None of them
appear in the user's formula list until the user adds them**, which
keeps the working list short while leaving the library open-ended.

| Pack | Contents |
|---|---|
| **Stoichiometry & solutions** | Moles from mass, molarity, molality, normality, dilution, mass fraction, ppm, percent yield, pH, pH/pOH, Henderson–Hasselbalch, ideal gas law, compressibility, density. Molar mass and % composition live in the species tool; **equation balancing and limiting reagent** are algorithms over a whole reaction, so they also move to the species tool (Plan 4). |
| **Fluids & transport** | Reynolds, Prandtl, Nusselt, Schmidt, Sherwood; Darcy–Weisbach; Colebrook–White and explicit friction-factor correlations; pipe pressure drop; pump head, hydraulic power and NPSH; Bernoulli; terminal settling velocity. |
| **Heat, mass transfer & thermo** | Sensible and latent heat duty; LMTD with correction factor; heat-exchanger area and effectiveness-NTU; overall U from resistances; Antoine vapour pressure; Raoult and Henry; relative volatility; isothermal flash. |
| **Reactors & unit ops** | Conversion, selectivity, yield; Arrhenius; batch, CSTR and PFR sizing; space time and residence time; mass and energy balance around a unit; Fenske minimum stages; Underwood minimum reflux. |

Each worked example's expected value is computed by an independent Python
reference implementation (unit conversions written by hand) and the engine
must reproduce it from the expression text alone; citations name the
textbook and chapter, without invented page numbers.

Each catalogue entry carries: id, version, name, category, expression,
variable definitions with units and typical ranges, a **literature
citation**, validity limits, and at least one worked example with an
expected value. The citation and validity limits are shown in the app —
for a work tool, knowing that a correlation is only valid for
`Re > 4000` matters as much as the number it returns.

Adding a catalogue formula copies it into the user's workspace with its
provenance recorded, so the user can edit their copy without losing the
link to the original.

---

## 6. Share and import

### Format

A `.chemcal` file is UTF-8 JSON:

```json
{
  "schema": 1,
  "kind": "formula",
  "exportedAt": "2026-11-09T00:00:00Z",
  "appVersion": "1.0.0",
  "payload": { "name": "...", "expression": "...", "variables": [] },
  "checksum": "sha256:..."
}
```

A link is `chemcal://i/<base64url(gzip(json))>`. A typical single
formula compresses to 150–400 bytes, giving a link of roughly 250–550
characters — comfortably inside WhatsApp and email limits.

### Three import paths

Android's file-type handling is unreliable: Gmail and WhatsApp commonly
deliver a `content://` URI with the extension stripped and the MIME type
flattened to `application/octet-stream`. The app therefore registers
**three redundant entry points**, any one of which is sufficient:

1. `ACTION_VIEW` intent filter on the `.chemcal` extension and custom
   MIME type — tapping the attachment.
2. `ACTION_SEND` intent filter — long-press, Share, ChemCal.
3. In-app Import button with a system file picker.

Plus a `chemcal://` deep-link filter for the link path.

### Import is previewed, never silent

An imported formula is someone else's content that will be trusted for
work numbers. Import shows a preview card — name, expression, variables,
units, source — with **Add** and **Discard**, and resolves name
collisions explicitly (keep both / overwrite / rename). One tap, but a
real audit point.

Validation before preview: schema version, checksum, expression parses,
all units resolve, AST within limits. A failure explains what is wrong
rather than failing silently.

### Known limitation

With no server, a recipient who lacks the app sees Android's own generic
"can't open file" message, which cannot be customised. Additionally
**Gmail blocks `.apk` attachments outright**, so the installer itself
must travel by WhatsApp document, Drive link, or direct download. The
payload format is designed so that an `https://` App Link with a proper
"install ChemCal" fallback page can be added in v2 without changing the
format or the import code.

---

## 7. Data and storage

Drift (SQLite) with typed queries and explicit migrations.

| Table | Purpose |
|---|---|
| `formulas` | User workspace: custom and added-from-catalogue, with provenance. |
| `variables` | Per-formula variable definitions: symbol, name, unit, default, uncertainty. |
| `history` | Saved runs: formula snapshot, inputs, result, uncertainty, timestamp. |
| `favourites` | Pinning and ordering. |
| `settings` | Sig-figs, unit-system preference, theme. |

History stores a **snapshot of the formula as it was run**, not a
reference to it. Editing a formula must not retroactively change what a
past calculation claims to have computed — in a work tool, that would be
falsifying a record.

Element data and the catalogue are bundled read-only assets, not
database rows; they version with the app.

Settings include **Backup all data** and **Restore**, producing a single
file the user can keep. With no cloud sync, this is the only protection
against a lost phone, so it is in v1 rather than deferred.

---

## 8. User interface

Material 3, with field conditions driving the choices:

- **Dark theme by default**, light theme available — but both tuned for
  high contrast, because phones get used outdoors in sunlight.
- **Large touch targets** (minimum 56 dp on calculator controls) —
  gloves and dirty screens are normal in a plant.
- **Numeric keypad with engineering notation** (`3.2e-5`) and unit
  selection adjacent to every input, never buried in a menu.
- **Result is always visible** while inputs scroll.

### Screens

1. **My Formulas** — searchable list, favourites, recents. Actions: new, browse catalogue, import.
2. **Calculator** — the core screen. Inputs with unit dropdowns, a collapsible uncertainty field per input, live result with ±, sig-fig control, tap any variable to make it the unknown, save to history, share.
3. **Catalogue** — pack, category, detail (with citation and validity limits), Add.
4. **Formula editor** — name, category, expression field with a chemistry/maths keypad, variable table, live validation, test values, save.
5. **Species tool** — periodic table, tap-to-build formulas, molar mass breakdown, % composition, mole/mass conversion.
6. **Unit converter** — standalone, covering every unit the engine knows.
7. **History** — filter, re-open, export.
8. **Settings** — display precision, unit-system preference, theme, backup/restore, about with data sources cited.

---

## 9. Testing strategy

Test-driven throughout, with the pure-Dart engine making exhaustive
numerical testing cheap.

- **Golden-value tests** for every catalogue formula: the expected answer
  comes from an independent Python reference implementation (§5), and the
  engine must reproduce it from the expression text alone. A formula does
  not ship without one.
- **Round-trip tests** for every catalogue formula: each worked example's
  answer is fed back in and every other variable is solved for in turn,
  which catches a squared form choosing the wrong root and roots the
  solver cannot reach.
- **Monte Carlo verification of uncertainty.** For a sample of formulas,
  the analytic AD propagation is checked against a Monte Carlo
  simulation of the same calculation. This catches propagation errors
  that no hand-checked example would reveal, and is the main reason to
  trust the ± figures.
- **Property tests:** unit round-trips are lossless; dimensional
  analysis rejects inconsistent expressions; share export then import
  reproduces the original exactly.
- **Parser tests** covering nested groups, hydrates, charges, unknown
  symbols, and malformed input.
- **Affine-temperature tests** specifically, as the highest-risk area.
- **Widget tests** for the calculator and editor; an **integration test**
  that fires a real `ACTION_VIEW` intent to prove import works.

---

## 10. Build and release

- **minSdk 24** (Android 7.0), targetSdk 36.
- **No `INTERNET` permission in the manifest.** The privacy claim is
  structural rather than a promise, and it is verifiable by anyone who
  inspects the APK.
- Release signing with a keystore created once; `key.properties` is
  gitignored. Losing this keystore means users must uninstall — and lose
  their data — before they can update, so backing it up is part of the
  release checklist.
- `flutter build apk --release` produces a **universal APK** for easy
  sharing by file, plus split-per-ABI builds for size if ever needed.
- Versioning: `versionName` semver, `versionCode` monotonic.

### Install experience, stated honestly

Tapping the APK is not literally one click the first time. The recipient
taps the file, Android asks whether to allow installs from that source
(a per-source permission since Android 8), they enable it, then tap
Install — about four taps the first time from a given app, two
thereafter. Play Protect additionally warns that the app is from an
unknown source, with an "Install anyway" button. This is inherent to
sideloading and is not something the app can remove; the README will say
so plainly so users are not surprised.

---

## 11. Build phases

| Phase | Deliverable | Done when |
|---|---|---|
| 1 | Engine core: Quantity, Dimension, units, AD uncertainty | Unit and uncertainty tests pass, including Monte Carlo checks |
| 2 | Chemical parser + element data | Parses the full test corpus; molar masses match CIAAW |
| 3 | Expression parser, evaluator, solver | Explicit and implicit formulas evaluate and invert correctly |
| 4 | Data layer and app shell | Formulas persist; app runs on a device |
| 5 | Calculator and editor screens | A custom formula can be authored and run end to end |
| 6 | Catalogue packs | All four packs present, each formula golden-tested |
| 7 | Share and import | Round-trip works through WhatsApp and Gmail on real devices |
| 8 | Species tool, converter, history, settings, backup | Feature complete |
| 9 | Release: signing, icon, README, APK | Installable APK produced and verified on a real phone |

---

## 12. Open questions

None blocking. Decisions deliberately deferred to v2: QR code sharing
(the payload format already supports it), `https://` App Links with an
install-fallback page, iOS build, correlated-input uncertainty.
