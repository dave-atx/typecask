// The shortlist page. The list is in this browser's localStorage and in the page's # as slugs, so a bookmark or a
// link keeps it. A link with someone else's list shows theirs and leaves the visitor's alone until they save it.
import { compare } from "./lib/compare.js";
import { wireCopy } from "./lib/copy.js";
import { count } from "./lib/count.js";
import { device } from "./lib/device.js";
import { addHeart } from "./lib/heart.js";
import { near } from "./lib/near.js";
import { read, slugs, watch, write } from "./lib/shortlist.js";
import { wireTyped } from "./lib/typed.js";
import { MOST_BYTES, entries, textEntry, zip } from "./lib/zip.js";

const page = document.getElementById("shortlist");
const by = (id) => document.getElementById(id);
const here = device();
const say = (text) => (by("list-status").textContent = text);
const size = (bytes) => (bytes >= 1e6 ? `${(bytes / 1e6).toFixed(1)} MB` : `${Math.max(1, Math.round(bytes / 1000))} KB`);
const plural = (number, one) => `${number} ${one}${number === 1 ? "" : "s"}`;

let catalog;
// Someone else's list, from the page's #, or null when it's the visitor's own.
let shared = null;
const rows = new Map();

// Only the catalog's own: a link can say anything, "constructor" included.
const known = (slug) => Object.hasOwn(catalog.fonts, slug);
const fromLink = () => {
  try {
    return slugs(decodeURIComponent(location.hash.slice(1)).split(",")).filter(known);
  } catch {
    return [];
  }
};
const own = () => read().filter(known);
const current = () => shared ?? own();
const address = (list) => `${location.origin}${location.pathname}${list.length ? `#${list.join(",")}` : ""}`;

// Someone else's list has its own title, and a box to save it from, so it can't be taken for the visitor's.
const lede = by("list-lede").textContent;
const heart = document.querySelector(".nav-heart");
const entitle = (isShared) => {
  by("list-title").textContent = isShared ? "Shared shortlist" : "My shortlist";
  document.title = document.title.replace(/^(My s|Shared s|S)hortlist/, by("list-title").textContent);
  if (isShared) heart.removeAttribute("aria-current");
  else heart.setAttribute("aria-current", "true");
};
const paintShared = () => {
  entitle(Boolean(shared));
  by("list-shared").hidden = !shared;
  const mine = own();
  const fresh = (shared ?? []).filter((slug) => !mine.includes(slug)).length;
  by("list-lede").textContent = !shared
    ? lede
    : mine.length && fresh
      ? `${plural(shared.length, "font")} from a link. Your own shortlist stays as it is until you save them.`
      : `${plural(shared.length, "font")} from a link, to compare in your own words and get together.`;
  if (!shared) return;
  by("list-had").hidden = fresh > 0;
  by("list-save").hidden = !fresh;
  by("list-save").textContent =
    fresh < shared.length ? `Save ${fresh} more to my shortlist` : "Save to my shortlist";
  by("list-own").hidden = !mine.length;
  by("list-own").textContent = `My shortlist (${mine.length}) →`;
};

const makeRow = (slug) => {
  const font = catalog.fonts[slug];
  const row = document.createElement("div");
  row.className = "spec-row";
  row.dataset.f = slug;
  if (font.w) {
    row.dataset.w = catalog.web + font.w[0];
    row.dataset.wb = font.w[1];
    if (font.w[2]) row.dataset.wv = font.w[2];
  }
  const link = document.createElement("a");
  link.className = "spec-link";
  link.href = `/fonts/${slug}/`;
  const meta = document.createElement("span");
  meta.className = "spec-meta";
  const name = document.createElement("b");
  name.textContent = font.n;
  const style = document.createElement("span");
  style.textContent = font.s;
  meta.append(name, style);
  if (font.x) {
    const personal = document.createElement("span");
    personal.textContent = "Personal use only";
    meta.append(personal);
  }
  const line = document.createElement("span");
  line.className = "spec-line";
  line.textContent = font.l ?? catalog.line;
  link.append(meta, line);
  row.append(link);

  const action = document.createElement("a");
  action.className = "row-action";
  if (here === "ios") {
    action.href = `/fonts/${slug}/`;
    action.textContent = "Install with Typecask";
  } else if (font.z) {
    const [path, bytes] = font.f ?? font.z;
    action.href = catalog.downloads + path;
    action.setAttribute("download", "");
    action.textContent = `Download, ${size(bytes)}`;
    action.addEventListener("click", () => count("download", font.t));
  } else {
    action.href = `/fonts/${slug}/#get`;
    action.textContent = "Download from its makers";
  }
  action.setAttribute("aria-label", `${action.textContent}: ${font.n}`);
  row.append(action);
  addHeart(row, slug, font.n);

  near([row], async () => {
    try {
      const face = await new FontFace(`tc-${slug}`, `url("/p/${font.p}")`).load();
      document.fonts.add(face);
      if (!row.whole) line.style.fontFamily = `"tc-${slug}", var(--ui)`;
      if (row.sample) row.sample.family = `"tc-${slug}", var(--ui)`;
    } catch {
      // The line stays in the page's own type.
    }
  });
  return row;
};

const paint = () => {
  const list = current();
  // A font whose heart was just turned off keeps its row until the page is next opened, so it can be put back.
  let added = false;
  for (const slug of list) {
    if (!rows.has(slug)) {
      added = true;
      rows.set(slug, makeRow(slug));
      by("list-wall").append(rows.get(slug));
    }
  }
  const fonts = list.map((slug) => catalog.fonts[slug]);
  by("list-empty").hidden = rows.size > 0;
  by("list-tools").hidden = !rows.size;
  by("list-count").textContent = plural(list.length, "font");
  paintShared();
  by("list-clear").hidden = Boolean(shared) || !list.length;

  by("list-views").hidden = comparable().length < 2;
  if (comparing && comparable().length < 2) view(false);
  else if (comparing && added) view(true);

  const zipped = fonts.filter((font) => font.z);
  const bytes = zipped.reduce((sum, font) => sum + font.z[1], 0);
  const left = fonts.filter((font) => !font.z).map((font) => font.n);
  by("get-all").hidden = here === "ios" || !zipped.length;
  by("get-all-button").textContent = `Download all · ${size(bytes)}`;
  by("get-all-button").disabled = bytes > MOST_BYTES;
  by("get-all-note").textContent =
    bytes > MOST_BYTES
      ? "That's too much for one download. Download the largest on their own."
      : left.length
        ? `One zip of every font file, with each license. Not in it, since only their makers have them: ${left.join(", ")}.`
        : "One zip of every font file, with each license.";

  const brewed = fonts.filter((font) => font.b).map((font) => font.t);
  const command = `brew install --cask ${brewed.join(" ")}`;
  by("get-brew").hidden = here === "ios" || here === "windows" || !brewed.length;
  by("get-brew").querySelector("code").textContent = command;
  const copy = by("get-brew").querySelector(".copy");
  copy.dataset.copy = command;
  copy.dataset.count = brewed.join(",");
  const unbrewed = fonts.filter((font) => !font.b).map((font) => font.n);
  by("get-brew-note").textContent = unbrewed.length ? `Homebrew doesn't have ${unbrewed.join(", ")}.` : "";

  by("get-phone").hidden = here !== "ios";
  by("list-link").dataset.copy = address(list);
  // What the Smart App Banner opens in the app, as head.html first sets it.
  const banner = document.querySelector('meta[name="apple-itunes-app"]');
  if (banner) {
    const link = `https://typecask.app/shortlist/${list.length ? `#${list.join("%2C")}` : ""}`;
    banner.content = banner.content.replace(/app-argument=[^,]*/, `app-argument=${link}`);
  }
  // Kept in the address, for a bookmark.
  if (!shared) history.replaceState(null, "", address(list));
};

// The rows a font with web faces has, so one whose heart was just turned off stays in the comparison too.
const comparable = () => [...rows.keys()].filter((slug) => catalog.fonts[slug].w);

let comparing = false;
const view = async (toCompare) => {
  comparing = toCompare;
  for (const [id, on] of [["view-list", !comparing], ["view-compare", comparing]]) {
    by(id).setAttribute("aria-pressed", on);
  }
  if (comparing) {
    try {
      await compare(page.dataset.compare, comparable(), by("typed").value.trim());
    } catch {
      say("The fonts couldn't be compared. Try again later.");
      if (comparing) view(false);
      return;
    }
  }
  by("compare").hidden = !comparing;
  by("list-view").hidden = comparing;
};

const open = () => {
  const linked = fromLink();
  shared = linked.length && linked.join() !== own().join() ? linked : null;
  rows.clear();
  by("list-wall").replaceChildren();
  paint();
};

const save = (blob, name) => {
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 60_000);
};

// Every family's zip, put into one: all the font files side by side, to select at once, and each license in a
// folder. Two fonts can have files of the same name, and the later one's go in a folder too.
const downloadAll = async () => {
  const fonts = current().map((slug) => catalog.fonts[slug]).filter((font) => font.z);
  const all = new Map();
  let done = 0;
  const fetched = await Promise.all(
    fonts.map(async (font) => {
      const response = await fetch(catalog.downloads + font.z[0]);
      if (!response.ok) throw new Error(font.n);
      const files = entries(await response.arrayBuffer());
      say(`Downloading: ${++done} of ${fonts.length}`);
      return files;
    }),
  );
  fonts.forEach((font, i) => {
    const folder = font.n.replaceAll("/", "-");
    for (const entry of fetched[i]) {
      if (entry.name === "Read Me.txt") continue;
      let { name } = entry;
      if (name === "LICENSE.txt") name = `Licenses/${folder}.txt`;
      else if (all.has(name.toLowerCase())) {
        if (all.get(name.toLowerCase()).crc === entry.crc) continue;
        name = `${folder}/${name}`;
      }
      all.set(name.toLowerCase(), { ...entry, name });
    }
  });
  const list = fonts.map((font) => `- ${font.n}: https://typecask.app/fonts/${font.u}/${font.x ? " (for personal use only)" : ""}`).join("\n");
  const note = `${plural(fonts.length, "font family").replace("familys", "families")} from https://typecask.app

${list}

To install them, select every font file and open them, then click Install (Font Book on a Mac). On Windows,
extract the zip first, then right-click the files and choose Install.

Each font belongs to its makers, and comes under the license in the Licenses folder.
`;
  const files = [...all.values()];
  files.push(textEntry("Read Me.txt", note, files[0].time));
  save(zip(files), "Typecask shortlist.zip");
  count("download", fonts.map((font) => font.t));
  say(`Downloaded ${plural(fonts.length, "font")} in Typecask shortlist.zip.`);
};

const start = async () => {
  // The title needn't wait for the catalog.
  const linked = location.hash.slice(1);
  entitle(Boolean(linked) && linked !== read().join());
  try {
    catalog = await (await fetch(page.dataset.fonts)).json();
  } catch {
    say("The list of fonts couldn't be loaded. Reload the page to try again.");
    return;
  }
  for (const [slug, font] of Object.entries(catalog.fonts)) font.u = slug;
  open();
  watch(paint);
  addEventListener("hashchange", open);
  wireCopy(page);
  wireTyped(by("typed"), () => [...rows.values()]);

  by("view-list").addEventListener("click", () => view(false));
  by("view-compare").addEventListener("click", () => view(true));
  by("list-save").addEventListener("click", () => {
    const added = shared;
    shared = null;
    rows.clear();
    by("list-wall").replaceChildren();
    write([...own(), ...added]);
    say("Saved to your shortlist.");
    by("list-count").focus();
  });
  by("list-clear").addEventListener("click", () => {
    write([]);
    rows.clear();
    by("list-wall").replaceChildren();
    paint();
    say("Shortlist cleared.");
    by("list-count").focus();
  });
  by("get-all-button").addEventListener("click", async () => {
    by("get-all-button").disabled = true;
    say("Downloading…");
    try {
      await downloadAll();
    } catch (error) {
      say(`The download didn't finish (${error.message}). Try again, or download each font on its own.`);
    }
    by("get-all-button").disabled = false;
  });
  by("brewfile").addEventListener("click", () => {
    const tokens = current().map((slug) => catalog.fonts[slug]).filter((font) => font.b).map((font) => font.t);
    save(new Blob([`${tokens.map((token) => `cask "${token}"`).join("\n")}\n`], { type: "application/octet-stream" }), "Brewfile");
    count("copy", tokens);
  });
};
start();
