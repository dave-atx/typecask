// The Compare page: up to four fonts in the visitor's own text, at one size, weight and line height. Which fonts is in
// the page's # as slugs, so the address is the comparison; the text stays on the page.
import { BLANK, EMS } from "./lib/blank-font.js";
import { wireCopy } from "./lib/copy.js";
import { addHeart } from "./lib/heart.js";
import { read, slugs, watch } from "./lib/shortlist.js";

const MOST = 4;
// A face over this waits to be asked for.
const LARGE = 3e6;
const TEXT = "The quick brown fox jumps over the lazy dog\n0123456789 &?! “Rag”";
const START = [
  ["inter", "roboto", "open-sans"],
  ["eb-garamond", "lora", "playfair-display"],
  ["jetbrains-mono", "fira-code", "source-code-pro"],
];

const by = (id) => document.getElementById(id);
const page = by("compare");
const text = by("compare-text");
const query = by("compare-q");
const found = by("compare-found");
const overlay = by("compare-overlay");
const say = (words) => (by("compare-status").textContent = words);
const element = (tag, className, words) => {
  const made = document.createElement(tag);
  if (className) made.className = className;
  if (words) made.textContent = words;
  return made;
};

let web = "";
let fonts = new Map();
let picked = [];
const cards = new Map();
const faces = new Map();
const allowed = new Set();

// ---- faces ----

const family = (face) => `tc-compare-${face.f.replace(/\W/g, "")}`;

// The face nearest the weight asked for, and the weight it can give.
const faceFor = (font, weight) => {
  const choices = font.f.map((face) => {
    const given = face.r ? Math.min(Math.max(weight, face.r[0]), face.r[1]) : face.w;
    return { face, given };
  });
  return choices.reduce((best, next) => (Math.abs(next.given - weight) < Math.abs(best.given - weight) ? next : best));
};

const load = (face) => {
  if (!faces.has(face.f)) {
    // The range lets CSS ask a variable font for a weight.
    const made = new FontFace(family(face), `url("${web}${face.f}")`, face.r ? { weight: face.r.join(" ") } : {});
    const loading = made.load().then((loaded) => document.fonts.add(loaded));
    faces.set(face.f, loading);
    loading.catch(() => faces.delete(face.f));
  }
  return faces.get(face.f);
};

const blank = new FontFace("tc-blank", `url("${BLANK}")`).load().then((loaded) => document.fonts.add(loaded));
const context = document.createElement("canvas").getContext("2d");

// The characters of the text a face hasn't got: those the blank font after it draws instead, eight ems wide.
const missing = async (face) => {
  await blank;
  context.font = `100px "${family(face)}", "tc-blank"`;
  return [...new Set(text.value)].filter(
    (character) =>
      !/[\s\p{M}\p{C}]/u.test(character) && Math.round(context.measureText(character).width) === EMS * 100,
  );
};

// ---- what's drawn ----

const style = (target, { face, given }) => {
  target.style.fontFamily = `"${family(face)}", var(--ui)`;
  target.style.fontWeight = face.r ? given : "normal";
  target.style.fontSize = `${by("compare-size").value}px`;
  target.style.lineHeight = by("compare-leading").value;
};
const weight = () => Number(by("compare-weight").value);

const makeCard = (slug) => {
  const font = fonts.get(slug);
  const card = element("article", "compare-card");
  const head = element("div", "compare-head");
  const name = element("h2");
  const link = element("a", "", font.n);
  link.href = `/fonts/${slug}/`;
  name.append(link);
  const remove = element("button", "compare-remove", "✕");
  remove.type = "button";
  remove.setAttribute("aria-label", `Remove ${font.n}`);
  remove.addEventListener("click", () => {
    choose(picked.filter((other) => other !== slug));
    say(`Removed ${font.n}.`);
    query.focus({ preventScroll: true });
  });
  head.append(name);
  addHeart(head, slug, font.n);
  head.append(remove);

  const facts = element("dl", "compare-facts");
  const fact = (label, value) => {
    const entry = element("div");
    const said = element("dd", "", value);
    entry.append(element("dt", "", label), said);
    facts.append(entry);
    return said;
  };
  fact("Design style", font.s);
  card.weight = fact("Weight");
  if (font.x) {
    fact("Lowercase height", `${font.x}% of the size`);
    fact("Average letter width", `${font.a}% of the size`);
  }
  card.missing = element("p", "compare-missing");
  card.missing.hidden = true;
  card.ask = element("button", "btn btn-small btn-quiet");
  card.ask.type = "button";
  card.ask.hidden = true;
  card.sample = element("p", "compare-sample");
  // The same words in every card, and in the box above them.
  card.sample.setAttribute("aria-hidden", "true");
  card.append(head, card.ask, card.sample, card.missing, facts);
  return card;
};

// Loads the face a card needs and sets its sample in it. Until then the card keeps the face it had.
const dress = async (slug) => {
  const font = fonts.get(slug);
  const card = cards.get(slug);
  const choice = faceFor(font, weight());
  card.weight.textContent = font.f.length > 1 || choice.face.r ? String(choice.given) : `${choice.given} only`;
  card.sample.textContent = text.value;
  card.wanted = choice;
  card.ask.hidden = true;
  if (choice.face.b > LARGE && !allowed.has(choice.face.f)) {
    card.ask.textContent = `Load ${font.n}, ${(choice.face.b / 1e6).toFixed(1)} MB`;
    card.ask.onclick = () => {
      allowed.add(choice.face.f);
      paint();
    };
    card.ask.hidden = false;
    return;
  }
  try {
    await load(choice.face);
  } catch {
    card.missing.textContent = "The font couldn't be loaded. Try again later.";
    card.missing.hidden = false;
    return;
  }
  // The weight or the fonts may have changed while it loaded.
  if (card.wanted !== choice) return;
  card.worn = choice;
  card.classList.add("is-loaded");
  style(card.sample, choice);
  const lacks = await missing(choice.face);
  if (card.wanted !== choice) return;
  card.missing.textContent = lacks.length ? `Doesn't have ${lacks.join(" ")}` : "";
  card.missing.hidden = !lacks.length;
};

// Each other font drawn over the first, a line at a time with their baselines together.
const paintOver = () => {
  const [first, ...others] = picked.filter((slug) => cards.get(slug).worn);
  by("compare-over").replaceChildren(
    ...others.map((slug) => {
      const figure = element("figure", "over");
      const caption = element("figcaption");
      caption.append(
        element("span", "over-a", fonts.get(first).n),
        " under ",
        element("span", "over-b", fonts.get(slug).n),
      );
      const lines = element("div", "over-lines");
      lines.setAttribute("aria-hidden", "true");
      for (const words of text.value.split("\n")) {
        const line = element("div", "over-line");
        for (const [name, which] of [["over-a", first], ["over-b", slug]]) {
          const span = element("span", name, words || "\u00a0");
          style(span, cards.get(which).worn);
          line.append(span);
        }
        lines.append(line);
      }
      figure.append(caption, lines);
      return figure;
    }),
  );
};

let painting = 0;
const paint = async () => {
  const mine = ++painting;
  for (const [id, unit] of [["compare-size", " px"], ["compare-weight", ""], ["compare-leading", ""]]) {
    by(id).parentElement.querySelector("output").textContent = by(id).value + unit;
  }
  by("compare-weight").disabled = !picked.some((slug) => fonts.get(slug).f.length > 1 || fonts.get(slug).f[0].r);
  const over = overlay.checked && picked.length > 1;
  by("compare-overlay-label").hidden = picked.length < 2;
  by("compare-over").hidden = !over;
  by("compare-grid").classList.toggle("is-over", over);
  await Promise.all(picked.map(dress));
  if (mine === painting && over) paintOver();
};

// ---- which fonts ----

const address = () => `${location.origin}${location.pathname}${picked.length ? `#${picked.join(",")}` : ""}`;

const offer = () => {
  const chip = (words, label, list) => {
    const button = element("button", "chip", words);
    button.type = "button";
    button.setAttribute("aria-label", label);
    button.addEventListener("click", () => choose(list));
    return button;
  };
  const name = (slug) => fonts.get(slug).n;
  let chips = [];
  if (picked.length < MOST) {
    chips = read()
      .filter((slug) => fonts.has(slug) && !picked.includes(slug))
      .slice(0, 8)
      .map((slug) => chip(`+ ${name(slug)}`, `Add ${name(slug)}, from your shortlist`, [...picked, slug]));
  }
  if (!picked.length) {
    for (const start of START) {
      const list = start.filter((slug) => fonts.has(slug));
      if (list.length > 1) chips.push(chip(list.map(name).join(", "), `Compare ${list.map(name).join(", ")}`, list));
    }
  }
  by("compare-offers").replaceChildren(...chips);
};

const choose = (list) => {
  picked = slugs(list).filter((slug) => fonts.has(slug)).slice(0, MOST);
  for (const slug of picked) if (!cards.has(slug)) cards.set(slug, makeCard(slug));
  by("compare-grid").replaceChildren(...picked.map((slug) => cards.get(slug)));
  by("compare-view").hidden = !picked.length;
  query.disabled = picked.length === MOST;
  query.placeholder = query.disabled ? "Four fonts, the most at once" : "Add a font";
  by("compare-link").dataset.copy = address();
  history.replaceState(null, "", address());
  // Text a font for another script can show, until the visitor has written their own.
  if (!text.edited) {
    const other = picked.map((slug) => fonts.get(slug).l).find(Boolean);
    text.value = other ? `${other}\n${TEXT}` : TEXT;
  }
  offer();
  paint();
};

const fromLink = () => {
  try {
    return decodeURIComponent(location.hash.slice(1)).split(",");
  } catch {
    return [];
  }
};

// Names that start with the words come before those that have them elsewhere, each most popular first.
const search = () => {
  const words = query.value.trim().toLowerCase();
  const matches = words
    ? [...fonts.values()].filter((font) => font.n.toLowerCase().includes(words) && !picked.includes(font.u))
    : [];
  const leads = (font) => font.n.toLowerCase().startsWith(words);
  const list = [...matches.filter(leads), ...matches.filter((font) => !leads(font))].slice(0, 8);
  found.replaceChildren(
    ...list.map((font) => {
      const item = element("li");
      const button = element("button", "", font.n);
      button.type = "button";
      button.append(element("span", "fine", font.s));
      button.addEventListener("click", () => add(font.u));
      item.append(button);
      return item;
    }),
  );
  found.hidden = !list.length;
  say(words && !list.length ? "No other font has that name." : "");
  return list;
};

const add = (slug) => {
  query.value = "";
  found.hidden = true;
  choose([...picked, slug]);
  say(`Added ${fonts.get(slug).n}.`);
  if (!query.disabled) query.focus({ preventScroll: true });
};

const start = async () => {
  try {
    const catalog = await (await fetch(page.dataset.fonts)).json();
    web = catalog.web;
    fonts = new Map(catalog.fonts.map((font) => [font.u, font]));
  } catch {
    say("The list of fonts couldn't be loaded. Reload the page to try again.");
    return;
  }
  wireCopy(page);
  choose(fromLink());
  watch(offer);
  addEventListener("hashchange", () => choose(fromLink()));

  query.addEventListener("input", search);
  query.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      const [first] = search();
      if (first) add(first.u);
    } else if (event.key === "Escape") found.hidden = true;
    else if (event.key === "ArrowDown") {
      event.preventDefault();
      found.querySelector("button")?.focus();
    }
  });
  found.addEventListener("keydown", (event) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (event.key === "Escape") {
      found.hidden = true;
      query.focus();
    }
    if (!step) return;
    event.preventDefault();
    const buttons = [...found.querySelectorAll("button")];
    (buttons[buttons.indexOf(document.activeElement) + step] ?? query).focus();
  });
  document.addEventListener("pointerdown", (event) => {
    if (!event.target.closest(".compare-pick")) found.hidden = true;
  });
  text.addEventListener("input", () => {
    text.edited = true;
    paint();
  });
  for (const id of ["compare-size", "compare-weight", "compare-leading"]) by(id).addEventListener("input", paint);
  overlay.addEventListener("change", paint);
};
start();
