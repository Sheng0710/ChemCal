// ChemCal user manual deck.
const pptxgen = require('pptxgenjs');
const fs = require('fs');
const path = require('path');
const { applyTheme } = require('C:/Users/Unknown/.claude/skills/synced/3fd523a4-76a3-404a-9b5c-289313b74dc4_94f6e27e-ec3d-4828-88b6-690aa652f61a/pptx/scripts/apply_theme.js');

const OUT = path.join(__dirname, 'ChemCal-User-Manual.pptx');

const THEME = {
  name: 'ChemCal Lab',
  headFontFace: 'Cambria',
  bodyFontFace: 'Calibri',
  colors: {
    dk1: '102426', lt1: 'FFFFFF', dk2: '0B3B3C', lt2: 'EEF4F4',
    accent1: '00897B', accent2: '4FD1C5', accent3: 'FF7043',
    accent4: 'FFC857', accent5: '5C6BC0', accent6: '8D99AE',
    hlink: '00897B', folHlink: '5C6BC0',
  },
};
const HEX = THEME.colors;
const DARK_BG = '0D1A1C';
const LIGHT_BG = 'F3F7F7';

const pres = new pptxgen();
pres.layout = 'LAYOUT_WIDE'; // 13.333 x 7.5
pres.title = 'ChemCal User Manual';
pres.author = 'ChemCal';
pres.subject = 'How to use the ChemCal app';
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
const C = pres.SchemeColor;

const img = (n) => path.join(__dirname, 'img', n + '.png');
const icon = (n, tone = 'w') => path.join(__dirname, 'icons', `${n}_${tone}.png`);

// ---------- layouts ----------
pres.defineSlideMaster({
  title: 'TITLE',
  background: { color: DARK_BG },
  objects: [
    { placeholder: { options: { name: 'title', type: 'title', x: 0.8, y: 2.0, w: 6.6, h: 1.6,
      fontFace: THEME.headFontFace, fontSize: 54, bold: true, color: C.background1, valign: 'bottom', align: 'left', margin: 0 },
      text: '' } },
    { placeholder: { options: { name: 'subtitle', type: 'body', x: 0.8, y: 3.75, w: 6.4, h: 1.4,
      fontFace: THEME.bodyFontFace, fontSize: 20, color: C.accent2, valign: 'top', align: 'left', margin: 0 }, text: '' } },
  ],
});
pres.defineSlideMaster({
  title: 'SECTION',
  background: { color: DARK_BG },
  objects: [
    { placeholder: { options: { name: 'number', type: 'body', x: 0.8, y: 1.9, w: 3, h: 1.4,
      fontFace: THEME.headFontFace, fontSize: 80, bold: true, color: C.accent2, align: 'left', margin: 0 }, text: '' } },
    { placeholder: { options: { name: 'title', type: 'title', x: 0.8, y: 3.3, w: 8, h: 1.0,
      fontFace: THEME.headFontFace, fontSize: 40, bold: true, color: C.background1, align: 'left', margin: 0 }, text: '' } },
    { placeholder: { options: { name: 'body', type: 'body', x: 0.8, y: 4.35, w: 6.5, h: 1.2,
      fontFace: THEME.bodyFontFace, fontSize: 18, color: C.background2, valign: 'top', align: 'left', margin: 0 }, text: '' } },
  ],
});
pres.defineSlideMaster({
  title: 'CONTENT',
  background: { color: LIGHT_BG },
  objects: [
    { placeholder: { options: { name: 'title', type: 'title', x: 0.6, y: 0.4, w: 12.1, h: 0.85,
      fontFace: THEME.headFontFace, fontSize: 34, bold: true, color: C.text1, valign: 'middle', align: 'left', margin: 0 },
      text: '' } },
    { text: { text: 'ChemCal  ·  User Manual', options: { x: 0.6, y: 7.0, w: 4, h: 0.3,
      fontFace: THEME.bodyFontFace, fontSize: 10, color: C.accent6, margin: 0 } } },
  ],
  slideNumber: { x: 12.2, y: 7.0, w: 0.6, h: 0.3, fontFace: THEME.bodyFontFace, fontSize: 10, color: HEX.accent6, align: 'right' },
});

// ---------- components ----------
const SCREEN_W = 1070, SCREEN_H = 1910; // cropped screenshot pixels

/** A phone frame holding a screenshot; returns a mapper from screen px to slide inches. */
function phone(slide, name, x, y, h, label) {
  const w = h * SCREEN_W / SCREEN_H;
  const pad = 0.11;
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, {
    x: x - pad, y: y - pad, w: w + 2 * pad, h: h + 2 * pad, rectRadius: 0.28,
    fill: { color: '1B2426' }, line: { color: '2E3B3D', width: 1 },
    shadow: { type: 'outer', color: '000000', opacity: 0.28, blur: 14, offset: 6, angle: 90 },
    objectName: `${label || name} frame`,
  });
  slide.addImage({ path: img(name), x, y, w, h, altText: label || name, objectName: label || name });
  return (px, py) => ({ x: x + (px - 5) / SCREEN_W * w, y: y + (py - 5) / SCREEN_H * h });
}

/** Numbered coral marker over a screenshot. */
function marker(slide, map, n, px, py) {
  const p = map(px, py);
  const d = 0.42;
  slide.addShape(pres.shapes.OVAL, {
    x: p.x - d / 2, y: p.y - d / 2, w: d, h: d, fill: { color: C.accent3 },
    line: { color: C.background1, width: 2 },
    shadow: { type: 'outer', color: '000000', opacity: 0.35, blur: 6, offset: 2, angle: 90 },
    objectName: `marker ${n}`,
  });
  slide.addText(String(n), { x: p.x - d / 2, y: p.y - d / 2, w: d, h: d, align: 'center', valign: 'middle',
    fontSize: 15, bold: true, color: C.background1, margin: 0, isTextBox: true, objectName: `marker ${n} label` });
}

/** Numbered step: coral circle, bold heading, description. */
function step(slide, n, x, y, w, head, body) {
  const d = 0.48;
  slide.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: C.accent3 }, objectName: `step ${n}` });
  slide.addText(String(n), { x, y, w: d, h: d, align: 'center', valign: 'middle', fontSize: 16, bold: true,
    color: C.background1, margin: 0, isTextBox: true, objectName: `step ${n} number` });
  slide.addText([
    { text: head, options: { bold: true, fontSize: 17, color: C.text1, breakLine: true } },
    { text: body, options: { fontSize: 14.5, color: '3F5153' } },
  ], { x: x + 0.65, y: y - 0.06, w: w - 0.65, h: 0.95, valign: 'top', margin: 0, isTextBox: true,
    objectName: `step ${n} text` });
}

/** Icon in a filled circle. */
function iconCircle(slide, name, x, y, d, fill) {
  slide.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: fill || C.accent1 }, objectName: `${name} circle` });
  const s = d * 0.56;
  slide.addImage({ path: icon(name, 'w'), x: x + (d - s) / 2, y: y + (d - s) / 2, w: s, h: s, altText: '', objectName: `${name} icon` });
}

/** White card with soft shadow. */
function card(slide, x, y, w, h, name) {
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.12, fill: { color: C.background1 },
    line: { color: 'DCE6E6', width: 0.75 },
    shadow: { type: 'outer', color: '6A8A8C', opacity: 0.18, blur: 10, offset: 3, angle: 90 }, objectName: name });
}

function tip(slide, x, y, w, h, text, tone = 'tip') {
  const fill = tone === 'warn' ? 'FFF1EB' : 'E3F4F2';
  const ic = tone === 'warn' ? 'MdWarningAmber' : 'MdLightbulb';
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.1, fill: { color: fill },
    line: { color: fill, width: 0.5 }, objectName: `${tone} box` });
  iconCircle(slide, ic, x + 0.18, y + (h - 0.5) / 2, 0.5, tone === 'warn' ? C.accent3 : C.accent1);
  slide.addText(text, { x: x + 0.85, y, w: w - 1.0, h, valign: 'middle', fontSize: 14, color: C.text1,
    margin: 0, isTextBox: true, objectName: `${tone} text` });
}

let sectionTitle = 'Welcome';
function content(title, notes) {
  const s = pres.addSlide({ masterName: 'CONTENT', sectionTitle });
  s.addText(title, { placeholder: 'title' });
  if (notes) s.addNotes(notes);
  return s;
}
function section(n, title, body, notes) {
  sectionTitle = title;
  pres.addSection({ title });
  const s = pres.addSlide({ masterName: 'SECTION', sectionTitle });
  s.addText(String(n).padStart(2, '0'), { placeholder: 'number' });
  s.addText(title, { placeholder: 'title' });
  s.addText(body, { placeholder: 'body' });
  if (notes) s.addNotes(notes);
  return s;
}

// ================= 1. Title =================
pres.addSection({ title: 'Welcome' });
{
  const s = pres.addSlide({ masterName: 'TITLE', sectionTitle: 'Welcome' });
  s.addText('ChemCal', { placeholder: 'title' });
  s.addText('User manual\nChemical engineering calculations with units and uncertainty, on your phone, fully offline',
    { placeholder: 'subtitle' });
  iconCircle(s, 'MdScience', 0.8, 1.05, 0.8, C.accent1);
  s.addShape(pres.shapes.OVAL, { x: 10.85, y: 0.2, w: 2.8, h: 2.8, fill: { color: C.accent1, transparency: 82 },
    line: { color: C.accent1, transparency: 100 }, objectName: 'glow' });
  phone(s, '15_mw_result', 8.05, 0.75, 6.0, 'ChemCal calculator showing 49.0360 ± 0.0081 g');
  s.addText('No account  ·  No internet  ·  No ads', { x: 0.8, y: 6.45, w: 6.4, h: 0.4, fontSize: 14,
    color: C.accent6, margin: 0, isTextBox: true, objectName: 'tagline' });
  s.addNotes('Welcome. ChemCal is a calculator for chemical engineers: write or pick a formula, enter values in any unit, and get the answer with its uncertainty. Everything stays on the phone.');
}

// ================= 2. What it does =================
{
  const s = content('What ChemCal does for you',
    'Four ideas run through the whole app. Every number carries a unit and an uncertainty, and any variable can be the unknown.');
  const items = [
    ['MdFunctions', 'Your own formulas', 'Type a formula once, reuse it forever. Variables appear automatically.'],
    ['MdStraighten', 'Units done for you', 'Enter mm, cP, psi or °C. ChemCal converts, and refuses kg + m.'],
    ['MdCalculate', 'Answers with ±', 'Give an uncertainty and the result shows value ± uncertainty, correctly rounded.'],
    ['MdLibraryBooks', '58 ready formulas', 'A catalogue of checked formulas, each with its source and limits.'],
  ];
  items.forEach(([ic, head, body], i) => {
    const x = 0.6 + i * 3.08, y = 1.75;
    card(s, x, y, 2.85, 3.55, `card ${head}`);
    iconCircle(s, ic, x + 0.3, y + 0.35, 0.85, C.accent1);
    s.addText(head, { x: x + 0.3, y: y + 1.4, w: 2.35, h: 0.5, fontSize: 19, bold: true, color: C.text1,
      fontFace: THEME.headFontFace, margin: 0, isTextBox: true, objectName: `${head} title` });
    s.addText(body, { x: x + 0.3, y: y + 1.95, w: 2.35, h: 1.4, fontSize: 14.5, color: '3F5153', valign: 'top',
      margin: 0, isTextBox: true, objectName: `${head} body` });
  });
  tip(s, 0.6, 5.65, 12.1, 0.95, 'Solve for anything: tap any variable to make it the unknown. The same formula answers "what is Re?" and "what diameter gives this Re?".');
}

// ================= 3. Install =================
{
  const s = content('Install in four taps',
    'Gmail blocks APK attachments, so send the installer by WhatsApp as a document, by Google Drive, or by USB cable. The Play Protect warning appears for every app installed outside the Play Store.');
  const steps = [
    ['MdDownload', '1  Get the file', 'Receive ChemCal.apk by WhatsApp (as a document), Google Drive or USB. Not Gmail: it blocks .apk files.'],
    ['MdTouchApp', '2  Tap the file', 'Open it from WhatsApp, Drive or the Files app.'],
    ['MdVerifiedUser', '3  Allow this source', 'Android asks once per app. Switch on "Allow from this source", then go back.'],
    ['MdInstallMobile', '4  Install', 'Tap Install. If Play Protect warns about an unknown developer, choose Install anyway.'],
  ];
  steps.forEach(([ic, head, body], i) => {
    const x = 0.6 + i * 3.08, y = 1.75;
    card(s, x, y, 2.85, 3.35, `install ${i + 1}`);
    iconCircle(s, ic, x + 0.3, y + 0.35, 0.85, C.accent3);
    s.addText(head, { x: x + 0.3, y: y + 1.4, w: 2.4, h: 0.5, fontSize: 19, bold: true, color: C.text1,
      fontFace: THEME.headFontFace, margin: 0, isTextBox: true, objectName: `install ${i + 1} title` });
    s.addText(body, { x: x + 0.3, y: y + 1.95, w: 2.4, h: 1.3, fontSize: 14, color: '3F5153', valign: 'top',
      margin: 0, isTextBox: true, objectName: `install ${i + 1} body` });
  });
  tip(s, 0.6, 5.45, 5.9, 1.15, 'Fully offline: ChemCal has no internet permission, so your formulas never leave the phone.');
  tip(s, 6.8, 5.45, 5.9, 1.15, 'Only install the APK from someone you trust. Compare its SHA-256 fingerprint if you were given one.', 'warn');
}

// ================= Section: Getting around =================
section(1, 'Getting around', 'The home screen holds the formulas you have chosen. Nothing is there until you add or write one.');

// ================= Home tour =================
{
  const s = content('Your home screen',
    'Point out each numbered control. Favourites stay at the top of the list.');
  const map = phone(s, '06_home_list', 0.95, 1.45, 5.35, 'Home screen with one formula');
  marker(s, map, 1, 540, 305);
  marker(s, map, 2, 1017, 137);
  marker(s, map, 3, 105, 494);
  marker(s, map, 4, 954, 494);
  marker(s, map, 5, 600, 1741);
  const x = 5.0, w = 7.6;
  step(s, 1, x, 1.5, w, 'Search', 'Find a formula by its name, category or the formula text itself.');
  step(s, 2, x, 2.5, w, 'Catalogue', 'Browse the 58 built-in formulas and add the ones you need.');
  step(s, 3, x, 3.5, w, 'Star', 'Starred formulas stay at the top of your list.');
  step(s, 4, x, 4.5, w, 'Menu', 'Edit or delete a formula. Deleting asks first, and keeps saved history.');
  step(s, 5, x, 5.5, w, 'New formula', 'Write your own formula from scratch.');
}

// ================= Section: Catalogue =================
section(2, 'The catalogue', 'Four packs of checked formulas: stoichiometry, fluids, heat and mass transfer, reactors and unit operations.');

{
  const s = content('Browse the four packs',
    'Every catalogue formula has a worked example that was checked against an independent calculation.');
  const m1 = phone(s, '02_catalogue', 0.95, 1.45, 5.35, 'Catalogue packs');
  marker(s, m1, 1, 900, 494);
  const m2 = phone(s, '03_fluids', 4.6, 1.45, 5.35, 'Fluids pack');
  marker(s, m2, 2, 900, 305);
  marker(s, m2, 3, 900, 494);
  const x = 8.3, w = 4.4;
  step(s, 1, x, 1.6, w, 'Pick a pack', 'Tap a pack to see its formulas.');
  step(s, 2, x, 2.85, w, 'Search the pack', 'Type part of a name or formula, e.g. "colebrook".');
  step(s, 3, x, 4.1, w, 'Open a formula', 'Each row shows its category and the formula itself.');
  tip(s, x, 5.35, w, 1.25, 'Nothing is added automatically. Your list holds only what you choose.');
}

{
  const s = content('Read it, then add it',
    'Validity matters as much as the number: a correlation used outside its range gives a confident wrong answer.');
  const m1 = phone(s, '04_entry', 0.95, 1.45, 5.35, 'Reynolds number details');
  marker(s, m1, 1, 1045, 940);
  marker(s, m1, 2, 1045, 1160);
  marker(s, m1, 3, 1045, 1330);
  marker(s, m1, 4, 860, 1700);
  const m2 = phone(s, '05_added', 4.6, 1.45, 5.35, 'Added to my formulas');
  marker(s, m2, 5, 860, 1741);
  const x = 8.3, w = 4.4;
  step(s, 1, x, 1.45, w, 'Validity', 'When the formula may be trusted.');
  step(s, 2, x, 2.45, w, 'Source', 'The textbook it comes from.');
  step(s, 3, x, 3.45, w, 'Worked example', 'Inputs and the checked answer.');
  step(s, 4, x, 4.45, w, 'Add to my formulas', 'Copies it to your list.');
  step(s, 5, x, 5.45, w, 'In my formulas', 'Already added, so no duplicates.');
}

// ================= Section: Calculating =================
section(3, 'Calculating', 'Type values in any unit you like. The answer updates as you type, with its uncertainty.');

{
  const s = content('Enter values in any unit',
    'The result is always pinned at the top. Changing a unit converts automatically: here diameter is in millimetres and viscosity in centipoise.');
  const map = phone(s, '08_calc_result', 0.95, 1.45, 5.35, 'Calculator with result 99600.8');
  marker(s, map, 1, 870, 283);
  marker(s, map, 2, 470, 1233);
  marker(s, map, 3, 820, 1233);
  marker(s, map, 4, 965, 1055);
  marker(s, map, 5, 860, 1741);
  const x = 5.0, w = 7.6;
  step(s, 1, x, 1.5, w, 'The answer, always on top', 'Updates the moment every input has a value.');
  step(s, 2, x, 2.5, w, 'Type each value', 'Engineering notation works: 3.2e-5. A decimal comma works too: 1,5.');
  step(s, 3, x, 3.5, w, 'Pick its unit', 'mm, cP, psi, °C ... ChemCal converts for you.');
  step(s, 4, x, 4.5, w, '± for uncertainty', 'Optional: add how sure you are of a value.');
  step(s, 5, x, 5.5, w, 'Save to history', 'Keeps the inputs, units and answer exactly as computed.');
}

{
  const s = content('Add uncertainty, get value ± uncertainty',
    'ChemCal follows the GUM convention: the uncertainty to two significant figures, and the value rounded to the same decimal place. Here a 1% uncertainty on velocity becomes a 1% uncertainty on Re.');
  const map = phone(s, '09_uncertainty', 0.95, 1.45, 5.35, 'Result 99600 ± 1000');
  marker(s, map, 1, 870, 283);
  marker(s, map, 2, 560, 1084);
  card(s, 5.0, 1.55, 7.7, 2.3, 'example card');
  s.addText([
    { text: 'Velocity  v = 2 ± 0.02 m/s', options: { fontSize: 18, color: C.text1, breakLine: true } },
    { text: 'Reynolds number', options: { fontSize: 14, color: C.accent6, breakLine: true } },
    { text: 'Re = 99600 ± 1000', options: { fontSize: 34, bold: true, color: C.accent1, fontFace: THEME.headFontFace } },
  ], { x: 5.35, y: 1.7, w: 7.1, h: 2.0, valign: 'middle', margin: 0, isTextBox: true, objectName: 'example text' });
  step(s, 1, 5.0, 4.15, 7.7, 'Read the ± as your margin', 'Rounded the standard way: two figures in the uncertainty, the value to match.');
  step(s, 2, 5.0, 5.1, 7.7, 'Tap ± next to any value', 'Enter its standard uncertainty in the same unit as the value.');
  tip(s, 5.0, 6.05, 7.7, 0.75, 'Chemistry formulas carry ± even with no input: atomic weights have uncertainty too.');
}

{
  const s = content('Solve for any variable',
    'Tap a variable symbol to make it the unknown. Formulas that cannot be rearranged, such as Colebrook, are solved numerically and labelled.');
  const map = phone(s, '11_solve_for', 0.95, 1.45, 5.35, 'Solving for diameter D');
  marker(s, map, 1, 60, 1444);
  marker(s, map, 2, 620, 696);
  marker(s, map, 3, 870, 283);
  const x = 5.0, w = 7.6;
  step(s, 1, x, 1.5, w, 'Tap the symbol', 'Tap D and it becomes the unknown ("Solving for this").');
  step(s, 2, x, 2.6, w, 'Fill in the rest', 'Re now has an input box. Enter the Reynolds number you want.');
  step(s, 3, x, 3.7, w, 'Read the answer', 'D = 0.05000 ± 0.00050 m. Change its unit with the picker beside it.');
  tip(s, x, 4.95, w, 0.85, '"Solved numerically" means ChemCal searched for the answer instead of rearranging. It is just as exact.');
  tip(s, x, 5.95, w, 0.85, '"Another solution may exist" means the formula has two answers. Type a starting guess in the box to pick the other.', 'warn');
}

// ================= Section: Your own formulas =================
section(4, 'Writing your own formula', 'Type the formula; ChemCal lists its variables and checks the units as you go.');

{
  const s = content('Write a formula',
    'The red box is the most useful part: it explains exactly what is wrong, in plain words, until the formula makes sense.');
  const map = phone(s, '12_editor_error', 0.95, 1.45, 5.35, 'Editor with a unit problem');
  marker(s, map, 1, 990, 325);
  marker(s, map, 2, 990, 690);
  marker(s, map, 3, 540, 980);
  marker(s, map, 4, 1010, 1300);
  marker(s, map, 5, 330, 1455);
  const x = 5.0, w = 7.6;
  step(s, 1, x, 1.5, w, 'Name it', 'A name you will recognise later.');
  step(s, 2, x, 2.5, w, 'Type the formula', 'Use = between the two sides, e.g.  m = n * MW("H2SO4")');
  step(s, 3, x, 3.5, w, 'Use the keypad', 'Quick keys for ^ * / ( ) sqrt( ln( exp( log10( MW("") inUnit(');
  step(s, 4, x, 4.5, w, 'Read the message', 'Here: the left side has no unit yet, the right side is kg/mol.');
  step(s, 5, x, 5.5, w, 'Variables appear by themselves', 'One card per variable, with its own unit.');
}

{
  const s = content('Set the units, then save',
    'Once both sides have the same dimension the box turns green and Save becomes active. The formula then appears on the home screen.');
  const m1 = phone(s, '13_editor_ready', 0.95, 1.45, 5.35, 'Editor ready to save');
  marker(s, m1, 1, 836, 985);
  marker(s, m1, 2, 836, 1484);
  marker(s, m1, 3, 540, 608);
  marker(s, m1, 4, 1017, 137);
  const m2 = phone(s, '14_home_two', 4.6, 1.45, 5.35, 'Home with two formulas');
  marker(s, m2, 5, 760, 683);
  const x = 8.3, w = 4.4;
  step(s, 1, x, 1.45, w, 'Unit for m', 'g for grams.');
  step(s, 2, x, 2.45, w, 'Unit for n', 'mol for moles.');
  step(s, 3, x, 3.45, w, 'Ready to save', 'Green means the units agree.');
  step(s, 4, x, 4.45, w, 'Tap the tick', 'Saves the formula.');
  step(s, 5, x, 5.45, w, 'It is in your list', 'Tap it to calculate.');
}

{
  const s = content('Chemistry inside formulas',
    'MW returns the molar mass from IUPAC atomic weights, with their uncertainty. Here 0.5 mol of sulfuric acid is 49.0360 ± 0.0081 g.');
  const map = phone(s, '15_mw_result', 0.95, 1.45, 5.35, 'Result 49.0360 ± 0.0081 g');
  marker(s, map, 1, 870, 283);
  marker(s, map, 2, 600, 868);
  const rows = [
    ['MW("H2SO4")', 'Molar mass, in kg/mol', 'Also hydrates and groups: CuSO4·5H2O, Ca(OH)2'],
    ['massFrac("H2O", "H")', 'Mass fraction of an element', '0.1119 for hydrogen in water'],
    ['atomCount("C6H12O6", "H")', 'Number of atoms', '12'],
    ['Fe^3+   NH4^+', 'Ions: put the charge after ^', '"Fe3+" is refused as ambiguous'],
  ];
  rows.forEach(([code, what, eg], i) => {
    const y = 1.5 + i * 1.12;
    card(s, 5.0, y, 7.7, 0.95, `chem row ${i + 1}`);
    s.addText(code, { x: 5.25, y, w: 3.3, h: 0.95, valign: 'middle', fontFace: 'Courier New', fontSize: 15,
      bold: true, color: C.accent1, margin: 0, isTextBox: true, objectName: `chem code ${i + 1}` });
    s.addText([
      { text: what, options: { bold: true, fontSize: 15, color: C.text1, breakLine: true } },
      { text: eg, options: { fontSize: 13, color: '3F5153' } },
    ], { x: 8.6, y, w: 3.95, h: 0.95, valign: 'middle', margin: 0, isTextBox: true, objectName: `chem text ${i + 1}` });
  });
  tip(s, 5.0, 6.0, 7.7, 0.8, 'Element symbols are case-sensitive: Co is cobalt, CO is carbon monoxide.');
}

// ================= Section: Reference =================
section(5, 'Quick reference', 'The formula language on one page, and what every message means.');

{
  const s = content('Formula language cheat sheet',
    'A one-page reference users can keep open.');
  const cols = [
    ['Operators', ['+  -  *  /', 'x^2    power', '( )    group', '=      two sides', '2*x, not 2x']],
    ['Functions', ['sqrt exp ln', 'log10', 'sin cos tan', 'abs min max', 'MW massFrac', 'atomCount', 'inUnit fromUnit']],
    ['Constants', ['R    gas const.', 'N_A  Avogadro', 'k_B  Boltzmann', 'F    Faraday', 'g0   9.80665', 'pi   e']],
    ['Units', ['kg/m3  Pa*s', 'kJ/(kg*K)', 'm3/h  L/min', 'psi bar atm', 'mm  kPa  MJ', 'K  °C  °F', 'ΔK Δ°C Δ°F']],
  ];
  cols.forEach(([head, lines], i) => {
    const x = 0.6 + i * 3.08, y = 1.5;
    card(s, x, y, 2.85, 4.2, `ref ${head}`);
    s.addText(head, { x: x + 0.25, y: y + 0.2, w: 2.4, h: 0.5, fontSize: 19, bold: true, color: C.accent1,
      fontFace: THEME.headFontFace, margin: 0, isTextBox: true, objectName: `ref ${head} title` });
    s.addText(lines.map((t, j) => ({ text: t, options: { breakLine: j < lines.length - 1 } })),
      { x: x + 0.25, y: y + 0.8, w: 2.45, h: 3.25, fontFace: 'Courier New', fontSize: 14, color: C.text1,
        valign: 'top', paraSpaceAfter: 6, margin: 0, isTextBox: true, objectName: `ref ${head} lines` });
  });
  tip(s, 0.6, 5.95, 12.1, 0.8, 'Temperatures: use K or °C for a temperature, and ΔK or Δ°C for a temperature difference. ChemCal refuses to mix them.', 'warn');
}

{
  const s = content('What the messages mean',
    'Every message is written to be acted on. None of them is a crash.');
  const rows = [
    ['Enter rho, v ... to calculate Re', 'Some inputs are still empty or half-typed.', 'Fill them in.'],
    ['the left side has dimension ...', 'The units of the two sides do not match.', 'Check each variable\'s unit.'],
    ['"1,000" is ambiguous', 'Could be one thousand or one.', 'Write 1000, or 1.000 for one.'],
    ['... is a temperature difference', 'A °C value was given for a ΔT, or the reverse.', 'Use Δ°C for differences.'],
    ['no solution was found', 'No value satisfies the equation with these inputs.', 'Check the inputs and the formula.'],
    ['another solution may exist', 'The formula has two answers.', 'Type a starting guess for the unknown.'],
  ];
  const header = ['You see', 'It means', 'Do this'].map((t) => ({ text: t, options: { bold: true,
    color: HEX.lt1, fill: { color: HEX.dk2 }, fontSize: 15 } }));
  const body = rows.map(([a, b, c], i) => [a, b, c].map((t, j) => ({ text: t, options: {
    fontSize: 13.5, color: HEX.dk1, fill: { color: i % 2 ? 'F7FAFA' : 'FFFFFF' },
    fontFace: j === 0 ? 'Courier New' : THEME.bodyFontFace, bold: j === 0 } })));
  s.addTable([header, ...body], { x: 0.6, y: 1.5, w: 12.1, colW: [4.3, 4.5, 3.3], rowH: 0.62,
    border: { type: 'solid', color: 'DCE6E6', pt: 0.75 }, valign: 'middle', margin: [0.06, 0.12, 0.06, 0.12],
    objectName: 'messages table' });
}

{
  const s = content('Good habits for trustworthy numbers',
    'These habits avoid the mistakes that produce a plausible but wrong number.');
  const items = [
    ['MdCheckCircle', 'Check the validity line', 'Dittus–Boelter only above Re 10 000; Stokes only for tiny particles.'],
    ['MdThermostat', 'Δ for temperature differences', 'A 10-degree rise is 10 Δ°C, not 10 °C (that is 283 K).'],
    ['MdStraighten', 'Let ChemCal convert', 'Enter values in the units you measured, never pre-convert by hand.'],
    ['MdCalculate', 'Give uncertainties', 'An answer with ± tells you how far to trust it.'],
    ['MdBookmarkAdd', 'Save to history', 'The record keeps the formula exactly as it was run, even if you edit it later.'],
    ['MdSecurity', 'Preview what you receive', 'Shared formulas are shown before they are added. Read them first.'],
  ];
  items.forEach(([ic, head, body], i) => {
    const col = i % 2, row = Math.floor(i / 2);
    const x = 0.6 + col * 6.15, y = 1.5 + row * 1.75;
    card(s, x, y, 5.95, 1.5, `habit ${i + 1}`);
    iconCircle(s, ic, x + 0.25, y + 0.33, 0.85, C.accent1);
    s.addText([
      { text: head, options: { bold: true, fontSize: 17, color: C.text1, breakLine: true } },
      { text: body, options: { fontSize: 14, color: '3F5153' } },
    ], { x: x + 1.3, y: y + 0.12, w: 4.5, h: 1.26, valign: 'middle', margin: 0, isTextBox: true,
      objectName: `habit ${i + 1} text` });
  });
}

{
  const s = content('Coming in the next version',
    'These features are designed and planned but not in this build yet.');
  const items = [
    ['MdShare', 'Share formulas', 'Send a formula by WhatsApp, Gmail or a link; the receiver previews and adds it.'],
    ['MdHistory', 'History screen', 'Browse, re-open and export saved calculations.'],
    ['MdBackup', 'Backup & restore', 'One file holding all your formulas and history.'],
    ['MdScience', 'Species tool', 'Periodic table, molar mass breakdown, reaction balancing, limiting reagent.'],
    ['MdBatteryChargingFull', 'Even lighter', 'Recalculates when you pause typing; a measured battery footprint.'],
    ['MdLock', 'Signed release', 'A permanent signing key so future updates install over this one.'],
  ];
  items.forEach(([ic, head, body], i) => {
    const col = i % 3, row = Math.floor(i / 3);
    const x = 0.6 + col * 4.1, y = 1.55 + row * 2.45;
    card(s, x, y, 3.85, 2.2, `soon ${i + 1}`);
    iconCircle(s, ic, x + 0.25, y + 0.25, 0.7, C.accent6);
    s.addText(head, { x: x + 1.1, y: y + 0.25, w: 2.6, h: 0.7, valign: 'middle', fontSize: 17, bold: true,
      color: C.text1, margin: 0, isTextBox: true, objectName: `soon ${i + 1} title` });
    s.addText(body, { x: x + 0.25, y: y + 1.1, w: 3.4, h: 1.0, valign: 'top', fontSize: 14, color: '3F5153',
      margin: 0, isTextBox: true, objectName: `soon ${i + 1} body` });
  });
}

// ================= Closing =================
{
  sectionTitle = 'Wrap-up';
  pres.addSection({ title: 'Wrap-up' });
  const s = pres.addSlide({ masterName: 'TITLE', sectionTitle });
  s.addText("You're ready", { placeholder: 'title' });
  s.addText('Pick a formula, enter your values, read value ± uncertainty.', { placeholder: 'subtitle' });
  const steps = [['MdLibraryBooks', 'Add from the catalogue'], ['MdEdit', 'Or write your own'], ['MdCalculate', 'Calculate with units and ±']];
  steps.forEach(([ic, t], i) => {
    const x = 8.0 + 0, y = 1.6 + i * 1.45;
    iconCircle(s, ic, x, y, 0.95, i === 2 ? C.accent3 : C.accent1);
    s.addText(t, { x: x + 1.2, y, w: 3.8, h: 0.95, valign: 'middle', fontSize: 20, bold: true,
      color: C.background1, margin: 0, isTextBox: true, objectName: `recap ${i + 1}` });
  });
  iconCircle(s, 'MdScience', 0.8, 1.05, 0.8, C.accent1);
  s.addNotes('Recap: catalogue or your own formula, then calculate. Questions?');
}

(async () => {
  await pres.writeFile({ fileName: OUT });
  await applyTheme(OUT, THEME);
  console.log('wrote', OUT);
})();
