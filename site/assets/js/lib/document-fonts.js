// The fonts a document uses, read in the browser from its bytes. Each reader returns { used, embedded }: the names of
// fonts some text is set in, and of those the file carries with it, which aren't missing anywhere.
import { entries } from "./zip.js";

// A document's text is a few megabytes at most. Far more is a file made to fill memory.
const MOST_UNPACKED = 300e6;
const EAST_ASIAN = /[\u1100-\u11ff\u2e80-\u9fff\uac00-\ud7ff\uf900-\ufaff\uff00-\uffef]/;
const COMPLEX = /[\u0590-\u08ff\u0900-\u109f\u1780-\u17ff\ufb1d-\ufdff\ufe70-\ufeff]/;

export class Unreadable extends Error {}

const unpack = async (data, format, budget) => {
  const reader = new Blob([data]).stream().pipeThrough(new DecompressionStream(format)).getReader();
  const parts = [];
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      budget.left -= value.length;
      if (budget.left < 0) throw new Unreadable("This file is too large to read here.");
      parts.push(value);
    }
  } catch (error) {
    // A PDF's stream can have a stray byte after it, which ends the stream in an error once it's all been read.
    if (error instanceof Unreadable || format !== "deflate" || !parts.length) throw error;
  }
  return new Uint8Array(await new Blob(parts).arrayBuffer());
};

// An Office file: a zip of XML, read a part at a time.
class Office {
  constructor(buffer) {
    this.parts = new Map(entries(buffer).map((entry) => [entry.name, entry]));
    this.budget = { left: MOST_UNPACKED };
  }
  named(pattern) {
    return [...this.parts.keys()].filter((name) => pattern.test(name));
  }
  async xml(name) {
    const part = this.parts.get(name);
    if (!part) return null;
    const data = part.method === 8 ? await unpack(part.data, "deflate-raw", this.budget) : part.data;
    const parsed = new DOMParser().parseFromString(new TextDecoder().decode(data), "application/xml");
    if (parsed.getElementsByTagName("parsererror").length) throw new Unreadable("This file is damaged.");
    return parsed;
  }
  all(names) {
    return Promise.all(names.map((name) => this.xml(name)));
  }
}

// Every element of that name, whichever namespace: Office has two, one for its strict files.
const each = (root, name) => (root ? [...root.getElementsByTagNameNS("*", name)] : []);
const attribute = (element, name) => {
  for (const { localName, value } of element?.attributes ?? []) if (localName === name) return value;
  return null;
};

// The theme's heading and body fonts, by script: latin, ea and cs.
const themeFonts = (theme) => {
  const read = (name) => {
    const [font] = each(theme, name);
    const of = (script) => attribute(each(font, script)[0], "typeface") || null;
    return { latin: of("latin"), ea: of("ea"), cs: of("cs") };
  };
  return { major: read("majorFont"), minor: read("minorFont") };
};

const word = async (office) => {
  const story = office.named(/^word\/(document|header\d*|footer\d*|footnotes|endnotes|comments)\.xml$/);
  const [theme] = await office.all(office.named(/^word\/theme\/theme\d+\.xml$/).slice(0, 1));
  const [stories, styles, table] = await Promise.all([
    office.all(story),
    office.xml("word/styles.xml"),
    office.xml("word/fontTable.xml"),
  ]);
  const themed = themeFonts(theme);
  const text = stories.map((part) => each(part, "t").map((run) => run.textContent).join("")).join("");
  const scripts = { ascii: "latin", hAnsi: "latin" };
  if (EAST_ASIAN.test(text)) scripts.eastAsia = "ea";
  if (COMPLEX.test(text)) scripts.cs = "cs";

  const used = new Set();
  const take = (fonts) => {
    for (const [slot, script] of Object.entries(scripts)) {
      const from = attribute(fonts, slot === "cs" ? "cstheme" : `${slot}Theme`);
      const name = from ? themed[from.startsWith("major") ? "major" : "minor"][script] : attribute(fonts, slot);
      if (name) used.add(name);
    }
  };

  // The styles the text uses, with those each is based on. A run that names no style has its paragraph's.
  const byId = new Map(each(styles, "style").map((style) => [attribute(style, "styleId"), style]));
  const wanted = [...byId.values()].filter(
    (style) => ["1", "true", "on"].includes(attribute(style, "default")) && attribute(style, "type") === "paragraph",
  );
  for (const part of stories) {
    for (const name of ["pStyle", "rStyle", "tblStyle"]) {
      for (const use of each(part, name)) wanted.push(byId.get(attribute(use, "val")));
    }
  }
  const seen = new Set();
  while (wanted.length) {
    const style = wanted.pop();
    if (!style || seen.has(style)) continue;
    seen.add(style);
    each(style, "rFonts").forEach(take);
    wanted.push(byId.get(attribute(each(style, "basedOn")[0], "val")));
  }
  each(each(styles, "docDefaults")[0], "rFonts").forEach(take);
  for (const part of stories) each(part, "rFonts").forEach(take);

  const embedded = each(table, "font")
    .filter((font) => each(font, "embedRegular").length)
    .map((font) => attribute(font, "name"));
  return { used: [...used], embedded };
};

const powerPoint = async (office) => {
  const slides = office.named(/^ppt\/slides\/slide\d+\.xml$/);
  // What the slides are built on: each one's layout, the layout's master, and the master's theme.
  const follow = async (parts, kind) => {
    const found = new Set();
    for (const part of parts) {
      const relations = await office.xml(part.replace(/([^/]+)$/, "_rels/$1.rels"));
      for (const relation of each(relations, "Relationship")) {
        if (!attribute(relation, "Type")?.endsWith(`/${kind}`)) continue;
        found.add(new URL(attribute(relation, "Target"), `https://x/${part}`).pathname.slice(1));
      }
    }
    return [...found];
  };
  const layouts = await follow(slides, "slideLayout");
  const masters = await follow(layouts, "slideMaster");
  const themes = (await office.all(await follow(masters, "theme"))).map(themeFonts);
  const parts = (await office.all([...slides, ...layouts, ...masters])).filter(Boolean);
  const text = parts.map((part) => each(part, "t").map((run) => run.textContent).join("")).join("");
  const scripts = ["latin"];
  if (EAST_ASIAN.test(text)) scripts.push("ea");
  if (COMPLEX.test(text)) scripts.push("cs");

  const used = new Set();
  for (const script of scripts) {
    for (const theme of themes) for (const font of [theme.major, theme.minor]) if (font[script]) used.add(font[script]);
    for (const part of parts) {
      for (const font of each(part, script)) {
        const name = attribute(font, "typeface");
        // +mj-lt and +mn-lt are the theme's, which are in already.
        if (name && !name.startsWith("+")) used.add(name);
      }
    }
  }
  const presentation = await office.xml("ppt/presentation.xml");
  const embedded = each(presentation, "embeddedFont").map((font) => attribute(each(font, "font")[0], "typeface"));
  return { used: [...used], embedded };
};

const excel = async (office) => {
  const [styles, strings] = await office.all(["xl/styles.xml", "xl/sharedStrings.xml"]);
  const fonts = each(each(styles, "fonts")[0], "font").map((font) => attribute(each(font, "name")[0], "val"));
  const formats = each(each(styles, "cellXfs")[0], "xf");
  const used = new Set(formats.map((format) => fonts[Number(attribute(format, "fontId") ?? 0)]));
  for (const font of each(strings, "rFont")) used.add(attribute(font, "val"));
  used.delete(undefined);
  used.delete(null);
  return { used: [...used], embedded: [] };
};

// A PDF: its font dictionaries, in the open or in compressed object streams. Nothing else is read, so it's matched
// as text rather than parsed.
const pdf = async (buffer) => {
  const bytes = new Uint8Array(buffer);
  const text = new TextDecoder("latin1").decode(bytes);
  if (/\/Encrypt\s+\d+\s+\d+\s+R/.test(text)) throw new Unreadable("This PDF is locked, so its fonts can't be read.");
  const budget = { left: MOST_UNPACKED };
  const objects = new Map();
  for (const [, number, body] of text.matchAll(/(?:^|[\r\n\s])(\d+)\s+\d+\s+obj\b([\s\S]*?)(?=endobj|stream[\r\n])/g)) {
    objects.set(number, body);
  }
  for (const match of text.matchAll(/<<(?:(?!>>\s*stream)[\s\S]){0,2000}?\/ObjStm\b[\s\S]{0,2000}?>>\s*stream\r?\n/g)) {
    const start = match.index + match[0].length;
    const end = text.indexOf("endstream", start);
    if (end < 0) continue;
    let data = bytes.subarray(start, end);
    if (/\/FlateDecode\b/.test(match[0])) {
      try {
        data = await unpack(data, "deflate", budget);
      } catch (error) {
        if (error instanceof Unreadable) throw error;
        continue;
      }
    }
    const inside = new TextDecoder("latin1").decode(data);
    const first = Number(match[0].match(/\/First\s+(\d+)/)?.[1] ?? 0);
    const at = inside.slice(0, first).trim().split(/\s+/).map(Number);
    for (let i = 0; i + 1 < at.length; i += 2) {
      objects.set(String(at[i]), inside.slice(first + at[i + 1], i + 3 < at.length ? first + at[i + 3] : undefined));
    }
  }
  const plain = (name) => {
    // #20 is how a PDF writes a space in a name; the bytes are UTF-8 in newer files.
    const raw = name.replace(/#([0-9a-f]{2})/gi, (_, hex) => String.fromCharCode(parseInt(hex, 16)));
    try {
      return new TextDecoder("utf-8", { fatal: true }).decode(Uint8Array.from(raw, (c) => c.charCodeAt(0)));
    } catch {
      return raw;
    }
  };
  const used = new Set();
  const embedded = new Set();
  for (const body of objects.values()) {
    const name = body.match(/\/BaseFont\s*\/([^\s/<>[\]()]+)/)?.[1];
    // A composite font is described by the one under it, and a Type 3 font is drawings with no name.
    if (!name || /\/Subtype\s*\/Type0\b/.test(body)) continue;
    const reference = body.match(/\/FontDescriptor\s+(\d+)\s+\d+\s+R/)?.[1];
    const descriptor = reference ? objects.get(reference) : body.match(/\/FontDescriptor\s*<<([\s\S]*?)>>/)?.[1];
    // With no descriptor it's one of the 14 fonts every PDF reader brings along, like Helvetica.
    if (/^[A-Z]{6}\+/.test(name) || !descriptor || /\/FontFile[23]?\b/.test(descriptor)) embedded.add(plain(name));
    else used.add(plain(name));
  }
  return { used: [...used], embedded: [...embedded], pdf: true };
};

export const documentFonts = async (buffer) => {
  const start = new Uint8Array(buffer, 0, Math.min(1024, buffer.byteLength));
  if (new TextDecoder("latin1").decode(start).includes("%PDF-")) return pdf(buffer);
  if (start[0] === 0xd0 && start[1] === 0xcf) {
    throw new Unreadable("This is an older Office file, or one with a password. Save a copy as .docx, .pptx, or .xlsx without one, and try that.");
  }
  let office;
  try {
    office = new Office(buffer);
  } catch {
    throw new Unreadable("This isn't a Word, PowerPoint, Excel, or PDF file.");
  }
  for (const [part, read] of [["word/document.xml", word], ["ppt/presentation.xml", powerPoint], ["xl/workbook.xml", excel]]) {
    if (!office.parts.has(part)) continue;
    const found = await read(office);
    const carried = new Set(found.embedded);
    return { ...found, used: found.used.filter((name) => !carried.has(name)) };
  }
  if (office.named(/^Index\/.*\.iwa$|^Index\.zip$/).length) {
    throw new Unreadable("Pages, Keynote, and Numbers files can't be read here yet. Open it, and type in the names from its missing-font warning.");
  }
  throw new Unreadable("This isn't a Word, PowerPoint, Excel, or PDF file.");
};
