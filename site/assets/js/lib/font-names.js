// Finds a font by the name a document has for it: "Open Sans SemiBold" from Word, "OpenSans-SemiBoldItalic" from a
// PDF. docs/missing-fonts.md has the rules and tests/font-names.json the cases, which the app's version has to pass too.

// Words that name a style rather than a family, when they end a name.
const STYLES = new Set(
  `thin hairline extra ultra semi demi light regular normal book roman medium bold black heavy italic oblique ital it
  variable vf mt ps psmt extralight ultralight semibold demibold extrabold ultrabold`.split(/\s+/),
);

// A name as its words: split at spaces, punctuation, and where a capital follows a small letter.
const spelled = (name) =>
  name
    .replace(/^[A-Z]{6}\+/, "")
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .replace(/(\p{Ll}|\d)(\p{Lu})/gu, "$1 $2")
    .split(/[^\p{L}\p{N}]+/u)
    .filter(Boolean);
const words = (name) => spelled(name).map((word) => word.toLowerCase());

// The name's keys to look up, the whole of it first, then without each style word that ends it.
export const keys = (name) => {
  const left = words(name);
  const found = [left.join("")];
  while (left.length > 1 && STYLES.has(left.at(-1))) {
    left.pop();
    found.push(left.join(""));
  }
  return found;
};

// A document's name for a style, as most fonts spell it. The empty ones say nothing about the style.
const SPELLED = {
  extlt: "ExtraLight", extralight: "ExtraLight", ultralight: "ExtraLight", lt: "Light", medm: "Medium", med: "Medium", md: "Medium",
  smbld: "SemiBold", semibold: "SemiBold", demibold: "SemiBold", bd: "Bold", bld: "Bold", extrabold: "ExtraBold", it: "Italic",
  ital: "Italic", obl: "Oblique", cond: "Condensed", mt: "", ps: "", psmt: "", vf: "", variable: "",
};
const HALVES = { extra: "Extra", ultra: "Extra", semi: "Semi", demi: "Semi", sm: "Semi" };

export const index = ({ fonts, alternatives, builtIn }, device) => {
  const free = new Map();
  // By popularity, so a name two families share is the better known one's.
  const ranked = Object.entries(fonts).sort(([, a], [, b]) => a.r - b.r);
  // A family's own name first: another's file may be named for it.
  for (const [slug, font] of ranked) {
    const key = keys(font.n)[0];
    if (!free.has(key)) free.set(key, slug);
  }
  for (const [slug, font] of ranked) {
    for (const name of font.a) for (const key of keys(name)) if (!free.has(key)) free.set(key, slug);
  }
  const standIns = new Map();
  for (const entry of alternatives) for (const name of [entry.n, ...entry.a]) standIns.set(keys(name)[0], entry);
  // A PDF's name for one may end in its maker's letters: ArialMT, TimesNewRomanPSMT.
  const has = new Map();
  for (const name of [...builtIn.all, ...(builtIn[device] ?? [])]) {
    for (const end of ["", "mt", "ps", "psmt"]) has.set(keys(name)[0] + end, name);
  }
  return { free, standIns, has };
};

const match = ({ free, standIns, has }, key) => {
  if (free.has(key)) return { free: free.get(key) };
  if (has.has(key)) return { builtIn: has.get(key) };
  if (standIns.has(key)) return { standIn: standIns.get(key) };
  return null;
};

// What a name is: { free: slug }, { builtIn: a name } for one this device has, { standIn: an alternatives entry }, or {}
// for one nothing is known of.
export const find = (names, name) => {
  for (const key of keys(name)) {
    const found = match(names, key);
    if (found) return found;
  }
  return {};
};

// A name's family, as the document spells it, and the style after it: "IBM Plex Sans SmBld" is IBM Plex Sans, SemiBold.
export const parts = (names, name) => {
  const all = words(name);
  const same = (a, b) => Boolean(b) && a.free === b.free && a.builtIn === b.builtIn && a.standIn === b.standIn;
  const found = find(names, name);
  let length = all.length;
  if (found.free || found.builtIn || found.standIn) {
    while (length > 1 && !same(found, match(names, all.slice(0, length).join("")))) length -= 1;
    for (let shorter = length - 1; shorter > 0; shorter -= 1) {
      if (same(found, match(names, all.slice(0, shorter).join("")))) length = shorter;
    }
    // Helvetica Neue has the same stand-ins as Helvetica, and is still a family of its own.
    while (found.standIn && length < all.length && !STYLES.has(all[length])) length += 1;
  } else {
    while (length > 1 && STYLES.has(all[length - 1])) length -= 1;
  }
  const style = [];
  let half = "";
  for (const word of all.slice(length)) {
    if (HALVES[word]) {
      half = HALVES[word];
      continue;
    }
    const full = SPELLED[word] ?? word[0].toUpperCase() + word.slice(1);
    if (full) style.push(half + full);
    half = "";
  }
  return { family: length === all.length ? name : spelled(name).slice(0, length).join(" "), style };
};
