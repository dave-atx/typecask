// Finds a font by the name a document has for it: "Open Sans SemiBold" from Word, "OpenSans-SemiBoldItalic" from a
// PDF. docs/missing-fonts.md has the rules and tests/font-names.json the cases, which the app's version has to pass too.

// Words that name a style rather than a family, when they end a name.
const STYLES = new Set(
  `thin hairline extra ultra semi demi light regular normal book roman medium bold black heavy italic oblique ital it
  variable vf mt ps psmt extralight ultralight semibold demibold extrabold ultrabold`.split(/\s+/),
);

// A name as its words, in lowercase: split at spaces, punctuation, and where a capital follows a small letter.
const words = (name) =>
  name
    .replace(/^[A-Z]{6}\+/, "")
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .replace(/(\p{Ll}|\d)(\p{Lu})/gu, "$1 $2")
    .toLowerCase()
    .split(/[^\p{L}\p{N}]+/u)
    .filter(Boolean);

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

export const index = ({ fonts, alternatives }) => {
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
  return { free, standIns };
};

// What a name is: { free: slug }, { standIn: an alternatives entry }, or {} for one nothing is known of.
export const find = ({ free, standIns }, name) => {
  for (const key of keys(name)) {
    if (free.has(key)) return { free: free.get(key) };
    if (standIns.has(key)) return { standIn: standIns.get(key) };
  }
  return {};
};
