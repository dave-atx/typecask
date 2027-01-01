// Which fonts a document uses, and a free one for each, from the file's own bytes: nothing is sent anywhere.
import { documentFonts, Unreadable } from "./lib/document-fonts.js";
import { find, index } from "./lib/font-names.js";
import { addHeart } from "./lib/heart.js";
import { read, write } from "./lib/shortlist.js";

const page = document.getElementById("missing");
const by = (id) => document.getElementById(id);
const say = (text) => (by("missing-status").textContent = text);
const KINDS = { spacing: "Same spacing", close: "Close spacing", look: "Similar look" };

let loading;
// Fetched the first time someone asks.
const load = () =>
  (loading ??= fetch(page.dataset.names)
    .then((response) => (response.ok ? response.json() : Promise.reject(new Error(response.status))))
    .then((data) => ({ ...data, index: index(data) }))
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

const row = (data, slug, asked, kind) => {
  const font = data.fonts[slug];
  const line = element("span", { className: "spec-line", text: font.l });
  line.setAttribute("aria-hidden", "true");
  const meta = element("span", { className: "spec-meta" }, element("b", { text: font.n }), element("span", { text: font.s }));
  if (kind) meta.append(element("span", { className: `alt-kind alt-${kind}`, text: KINDS[kind] }));
  const made = element("div", { className: "spec-row" }, element("a", { className: "spec-link", href: `/fonts/${slug}/` }, meta, line));
  if (asked) made.prepend(element("p", { className: "missing-asked", text: asked }));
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

const group = (title, note, ...children) =>
  element("section", {}, element("div", { className: "bar missing-group" }, element("h3", { text: title }), element("p", { text: note })), ...children);

const show = async (names, source) => {
  const data = await load();
  const free = new Map();
  const standIns = new Map();
  const unknown = new Set();
  for (const name of names) {
    const found = find(data.index, name);
    if (found.free) free.set(found.free, [...(free.get(found.free) ?? []), name]);
    else if (found.standIn) standIns.set(found.standIn, [...(standIns.get(found.standIn) ?? []), name]);
    else unknown.add(name);
  }
  const groups = [];
  if (free.size) {
    const rows = [...free].map(([slug, asked]) => row(data, slug, asked.join(", ")));
    groups.push(group("Free here", "The fonts themselves. Install them, and your document shows as it was made.", element("div", { className: "wall" }, ...rows)));
  }
  if (standIns.size) {
    const walls = [...standIns].flatMap(([entry, asked]) => [
      element("div", { className: "bar missing-for" }, element("h4", { text: asked.join(", ") }), element("a", { className: "more", href: entry.u, text: "How they compare →" })),
      element("div", { className: "wall" }, ...entry.m.map(({ f, k }) => row(data, f, null, k))),
    ]);
    groups.push(group("Free stand-ins", "These belong to someone, and many come with Windows, Office, or a Mac. If yours are missing, use one of these instead.", ...walls));
  }
  if (unknown.size) {
    groups.push(
      group(
        "Not found",
        "These aren't in the catalog, and there's no stand-in picked for them yet. They may be for sale, made for one company, or come with an app.",
        element("ul", { className: "bar missing-unknown" }, ...[...unknown].sort().map((name) => element("li", { text: name }))),
      ),
    );
  }
  const count = free.size + standIns.size + unknown.size;
  by("groups").replaceChildren(...groups);
  by("results").hidden = false;
  by("results-title").textContent = `${count} ${count === 1 ? "font" : "fonts"} ${source ? `in ${source}` : "looked up"}`;
  const all = [...free.keys(), ...[...standIns.keys()].map((entry) => entry.m[0].f)];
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
  if (names.length) show(names).catch(fail);
});
