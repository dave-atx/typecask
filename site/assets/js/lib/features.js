// The OpenType features to offer switches for, by tag, named as the app names them (Typecask/SpecimenFeatures.swift). The
// rest are ones a browser turns on by itself, or that only some scripts need.
const NAMES = {
  smcp: "Small capitals",
  c2sc: "Capitals to small capitals",
  onum: "Oldstyle figures",
  lnum: "Lining figures",
  pnum: "Proportional figures",
  tnum: "Tabular figures",
  zero: "Slashed zero",
  frac: "Fractions",
  sups: "Superscripts",
  subs: "Subscripts",
  sinf: "Scientific inferiors",
  ordn: "Ordinals",
  case: "Case-sensitive forms",
  dlig: "Discretionary ligatures",
  hlig: "Historical ligatures",
  titl: "Titling alternates",
  swsh: "Swashes",
  salt: "Stylistic alternates",
};
const ORDER = Object.keys(NAMES);

// Each as its tag and name: the named ones, then the stylistic sets, then the character variants, by the names their
// designer gave them or by number.
export const switches = (tags, given = {}) => {
  // Some designers give one name to two.
  const shared = (name) => tags.filter((tag) => given[tag] === name).length > 1;
  const numbered = (prefix, name) =>
    tags
      .filter((tag) => tag.startsWith(prefix) && Number(tag.slice(2)) > 0)
      .sort()
      .map((tag) => [tag, given[tag] ? given[tag] + (shared(given[tag]) ? ` (${tag})` : "") : `${name} ${Number(tag.slice(2))}`]);
  return [
    ...ORDER.filter((tag) => tags.includes(tag)).map((tag) => [tag, NAMES[tag]]),
    ...numbered("ss", "Stylistic set"),
    ...numbered("cv", "Character variant"),
  ];
};

// Two of these at once ask for opposite things, so one turns the other off.
const OPPOSITE = { onum: "lnum", lnum: "onum", pnum: "tnum", tnum: "pnum", sups: "subs", subs: "sups" };
export const opposite = (tag) => OPPOSITE[tag];
