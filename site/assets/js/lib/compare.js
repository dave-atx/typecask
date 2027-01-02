// The shortlist's Compare view: up to four of its fonts in the visitor's own text, at one size, weight and line height.
import { BLANK, EMS } from "./blank-font.js";
import { addHeart } from "./heart.js";

const MOST = 4;
// A face over this waits to be asked for.
const LARGE = 3e6;
const TEXT = "The quick brown fox jumps over the lazy dog\n0123456789 &?! “Rag”";

const by = (id) => document.getElementById(id);
const text = by("compare-text");
const overlay = by("compare-overlay");
const element = (tag, className, words) => {
  const made = document.createElement(tag);
  if (className) made.className = className;
  if (words) made.textContent = words;
  return made;
};

let web = "";
let fonts = new Map();
let listed = [];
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
  const name = element("h3");
  const link = element("a", "", font.n);
  link.href = `/fonts/${slug}/`;
  name.append(link);
  head.append(name);
  addHeart(head, slug, font.n);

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

// A chip for each font on the list, to choose which four when there are more. At least one stays.
const offer = () => {
  const full = picked.length === MOST;
  by("compare-pick").hidden = listed.length < 3;
  by("compare-pick").replaceChildren(
    ...listed.map((slug) => {
      const on = picked.includes(slug);
      const chip = element("button", on ? "chip is-on" : "chip", fonts.get(slug).n);
      chip.type = "button";
      chip.dataset.slug = slug;
      chip.setAttribute("aria-pressed", on);
      chip.disabled = on ? picked.length === 1 : full;
      return chip;
    }),
  );
};

const choose = (list) => {
  picked = list;
  for (const slug of picked) if (!cards.has(slug)) cards.set(slug, makeCard(slug));
  by("compare-grid").replaceChildren(...picked.map((slug) => cards.get(slug)));
  // Text a font for another script can show, until the visitor has written their own.
  if (!text.edited) {
    const other = picked.map((slug) => fonts.get(slug).l).find(Boolean);
    text.value = other ? `${other}\n${TEXT}` : TEXT;
  }
  offer();
  paint();
};

const start = async (url) => {
  const catalog = await (await fetch(url)).json();
  web = catalog.web;
  fonts = new Map(catalog.fonts.map((font) => [font.u, font]));
  by("compare-pick").addEventListener("click", (event) => {
    const slug = event.target.closest("button")?.dataset.slug;
    if (!slug) return;
    // In the list's order, however they're chosen.
    const on = picked.includes(slug);
    choose(listed.filter((other) => (other === slug ? !on : picked.includes(other))));
    by("compare-pick").querySelector(`[data-slug="${slug}"]`).focus();
  });
  text.addEventListener("input", () => {
    text.edited = true;
    paint();
  });
  for (const id of ["compare-size", "compare-weight", "compare-leading"]) by(id).addEventListener("input", paint);
  overlay.addEventListener("change", paint);
};

// Compares the fonts of a list, from the file at url: those chosen before that are still on it, or its first four.
// typed is what the visitor wrote over the list, if anything.
let started;
export const compare = async (url, list, typed) => {
  started ??= start(url);
  try {
    await started;
  } catch (error) {
    started = undefined;
    throw error;
  }
  listed = list.filter((slug) => fonts.has(slug));
  if (typed && !text.edited) {
    text.value = typed;
    text.edited = true;
  }
  const kept = listed.filter((slug) => picked.includes(slug));
  choose(kept.length > 1 ? kept : listed.slice(0, MOST));
};
