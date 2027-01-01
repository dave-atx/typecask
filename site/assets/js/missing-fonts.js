// Which fonts a document uses, and a free one for each, from the file's own bytes: nothing is sent anywhere.
import { device as visitors } from "./lib/device.js";
import { documentFonts, Unreadable } from "./lib/document-fonts.js";
import { find, index, parts } from "./lib/font-names.js";
import { addHeart } from "./lib/heart.js";
import { read, write } from "./lib/shortlist.js";

const page = document.getElementById("missing");
const by = (id) => document.getElementById(id);
const say = (text) => (by("missing-status").textContent = text);
const device = visitors();
const DEVICES = { ios: /iPhone/.test(navigator.userAgent) ? "your iPhone" : "your iPad", mac: "your Mac", windows: "Windows" };
const KINDS = { spacing: "Same spacing", close: "Close spacing", look: "Similar look" };

let loading;
// Fetched the first time someone asks.
const load = () =>
  (loading ??= fetch(page.dataset.names)
    .then((response) => (response.ok ? response.json() : Promise.reject(new Error(response.status))))
    .then((data) => ({ ...data, index: index(data, device) }))
    .catch((error) => {
      loading = undefined;
      throw error;
    }));

const element = (name, { text, ...properties } = {}, ...children) => {
  const made = Object.assign(document.createElement(name), properties);
  if (text) made.textContent = text;
  made.append(...children);
  return made;
};

const row = (data, slug, kind) => {
  const font = data.fonts[slug];
  const line = element("span", { className: "spec-line", text: font.l });
  line.setAttribute("aria-hidden", "true");
  const meta = element("span", { className: "spec-meta" }, element("b", { text: font.n }), element("span", { text: font.s }));
  if (kind) meta.append(element("span", { className: `alt-kind alt-${kind}`, text: KINDS[kind] }));
  const made = element("div", { className: "spec-row" }, element("a", { className: "spec-link", href: `/fonts/${slug}/` }, meta, line));
  addHeart(made, slug, font.n);
  new FontFace(`tc-${slug}`, `url("/p/${font.p}")`).load().then(
    (face) => {
      document.fonts.add(face);
      line.style.fontFamily = `"tc-${slug}", var(--ui)`;
    },
    () => {},
  );
  return made;
};

// A font in the document: its name, what can be done about it, the styles its text is in, and the fonts to get.
const card = (data, { name, found, styles }) => {
  const head = element("div", { className: "bar found-head" }, element("h3", { text: name }));
  const made = element("section", { className: "found-font" }, head);
  const what = (...children) => head.append(element("span", { className: "found-what" }, ...children));
  if (found.free) {
    what("Free to download");
    made.append(element("div", { className: "wall" }, row(data, found.free)));
  } else if (found.builtIn) what(`Comes with ${DEVICES[device] ?? "most devices"}`);
  else if (found.standIn) {
    what("Use one of these instead. ", element("a", { className: "more", href: found.standIn.u, text: "How they compare →" }));
    made.append(element("div", { className: "wall" }, ...found.standIn.m.map(({ f, k }) => row(data, f, k))));
  } else what("No free match");
  if (styles.size) head.append(element("p", { className: "fine found-styles", text: [...styles].join(", ") }));
  return made;
};

// The names as fonts: "IBM Plex Sans SmBld" and "IBM Plex Sans Light" are two styles of one.
const gather = (data, used) => {
  const fonts = new Map();
  for (const { name, styles } of used) {
    const found = find(data.index, name);
    const { family, style } = parts(data.index, name);
    const key = found.free ?? found.builtIn ?? family.toLowerCase();
    if (!fonts.has(key)) {
      const title = found.free ? data.fonts[found.free].n : (found.builtIn ?? family);
      fonts.set(key, { name: title, found, styles: new Set() });
    }
    for (const { bold, italic } of styles.length ? styles : [{}]) {
      const all = style.filter((one) => one !== "Regular");
      if (bold && !all.includes("Bold")) all.push("Bold");
      if (italic && !all.includes("Italic")) all.push("Italic");
      fonts.get(key).styles.add(all.join(" ") || "Regular");
    }
  }
  const order = ({ found }) => (found.free ? 0 : found.standIn ? 1 : found.builtIn ? 3 : 2);
  return [...fonts.values()].sort((a, b) => order(a) - order(b));
};

const show = async (used, source) => {
  const data = await load();
  const fonts = gather(data, used);
  by("groups").replaceChildren(...fonts.map((font) => card(data, font)));
  by("results").hidden = false;
  by("results-title").textContent = `${fonts.length} ${fonts.length === 1 ? "font" : "fonts"} ${source ? `in ${source}` : "looked up"}`;
  const all = fonts.map(({ found }) => found.free ?? found.standIn?.m[0].f).filter(Boolean);
  const save = by("save-all");
  save.hidden = !all.length;
  save.disabled = false;
  save.textContent = `Add ${all.length === 1 ? "it" : `all ${all.length}`} to my shortlist`;
  save.onclick = () => {
    write([...read(), ...all]);
    save.disabled = true;
    save.textContent = "On your shortlist";
  };
  say("");
  by("results-title").focus();
};

const fail = (error) => {
  by("results").hidden = true;
  say(error instanceof Unreadable ? error.message : "Something went wrong reading that. Try again, or type the names in.");
  if (!(error instanceof Unreadable)) console.error(error);
};

const open = async (file) => {
  if (!file) return;
  say(`Reading ${file.name}…`);
  try {
    if (file.size > 500e6) throw new Unreadable("This file is too large to read here.");
    const { used, pdf } = await documentFonts(await file.arrayBuffer());
    if (!used.length) {
      by("results").hidden = true;
      say(pdf ? `${file.name} brings its own fonts, so nothing's missing.` : `${file.name} doesn't name any fonts.`);
      return;
    }
    await show(used, file.name);
  } catch (error) {
    fail(error);
  }
};

by("file").addEventListener("change", (event) => {
  open(event.target.files[0]);
  // So choosing the same file again reads it again.
  event.target.value = "";
});
const drop = by("drop");
for (const type of ["dragover", "drop"]) page.addEventListener(type, (event) => event.preventDefault());
page.addEventListener("dragover", () => drop.classList.add("is-over"));
page.addEventListener("dragleave", (event) => page.contains(event.relatedTarget) || drop.classList.remove("is-over"));
page.addEventListener("drop", (event) => {
  drop.classList.remove("is-over");
  open(event.dataTransfer.files[0]);
});
by("names-form").addEventListener("submit", (event) => {
  event.preventDefault();
  const names = [...new Set(by("names").value.split(/[,;\n]+/).map((name) => name.trim()).filter(Boolean))];
  if (names.length) show(names.map((name) => ({ name, styles: [] }))).catch(fail);
});
