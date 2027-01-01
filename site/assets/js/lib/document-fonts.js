// The fonts a document uses, read in the browser from its bytes. Each reader returns { used, embedded }: the fonts some
// text is set in, as { name, styles: [{ bold, italic }] }, and the names of those the file carries with it, which aren't
// missing anywhere.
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
  async text(name) {
    const part = this.parts.get(name);
    if (!part) return null;
    return new TextDecoder().decode(part.method === 8 ? await unpack(part.data, "deflate-raw", this.budget) : part.data);
  }
  async xml(name) {
    const text = await this.text(name);
    if (text === null) return null;
    const parsed = new DOMParser().parseFromString(text, "application/xml");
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

// The nearest element of that name around this one.
const ancestor = (element, name) => {
  let at = element?.parentElement;
  while (at && at.localName !== name) at = at.parentElement;
  return at;
};
const child = (element, name) => [...(element?.children ?? [])].find(({ localName }) => localName === name);
const on = (element) => !["0", "false", "off"].includes(attribute(element, "val"));

// The fonts found: each name, with the styles its text is in.
class Found {
  constructor() {
    this.fonts = new Map();
  }
  add(name, bold = false, italic = false) {
    if (!name) return;
    const styles = this.fonts.get(name) ?? this.fonts.set(name, new Map()).get(name);
    styles.set(`${bold}${italic}`, { bold, italic });
  }
  list() {
    return [...this.fonts].map(([name, styles]) => ({ name, styles: [...styles.values()] }));
  }
}

// Which of an element's fonts a piece of text takes, by its letters.
const split = (text) => {
  const slots = new Set();
  for (const letter of text) {
    if (/\s/.test(letter)) continue;
    slots.add(EAST_ASIAN.test(letter) ? "ea" : COMPLEX.test(letter) ? "cs" : letter < "\u0080" ? "ascii" : "latin");
  }
  return slots;
};

const SLOTS = { ascii: "ascii", latin: "hAnsi", ea: "eastAsia", cs: "cs" };

// Each run of text has the font its own properties name, or its character style's, its paragraph's, its table's, or the
// document's, whichever comes first. A font named only where there's no text isn't used.
const word = async (office) => {
  const story = office.named(/^word\/(document|header\d*|footer\d*|footnotes|endnotes)\.xml$/);
  const [theme] = await office.all(office.named(/^word\/theme\/theme\d+\.xml$/).slice(0, 1));
  const [stories, styles, table] = await Promise.all([
    office.all(story),
    office.xml("word/styles.xml"),
    office.xml("word/fontTable.xml"),
  ]);
  const themed = themeFonts(theme);
  const byId = new Map(each(styles, "style").map((style) => [attribute(style, "styleId"), style]));
  const normal = [...byId.values()].find(
    (style) => attribute(style, "type") === "paragraph" && ["1", "true", "on"].includes(attribute(style, "default")),
  );
  const defaults = child(child(each(styles, "docDefaults")[0], "rPrDefault"), "rPr");

  // A style's run properties, then those of each style it's based on.
  const chains = new Map();
  const chain = (style) => {
    if (!style) return [];
    if (!chains.has(style)) {
      const seen = new Set();
      for (let at = style; at && !seen.has(at); at = byId.get(attribute(child(at, "basedOn"), "val"))) seen.add(at);
      chains.set(style, [...seen].map((each) => child(each, "rPr")).filter(Boolean));
    }
    return chains.get(style);
  };
  const styleOf = (properties, name) => byId.get(attribute(child(properties, name), "val"));

  const found = new Found();
  for (const part of stories) {
    for (const run of each(part, "r")) {
      // An equation's runs are in the math font, which Office brings along.
      if (run.namespaceURI.includes("/math")) continue;
      const symbols = [...run.children].filter(({ localName }) => localName === "sym");
      for (const symbol of symbols) found.add(attribute(symbol, "font"));
      const text = [...run.children].filter(({ localName }) => localName === "t").map((piece) => piece.textContent).join("");
      const slots = split(text);
      if (!slots.size) continue;
      const own = child(run, "rPr");
      const paragraph = child(ancestor(run, "p"), "pPr");
      const grid = child(ancestor(run, "tbl"), "tblPr");
      const from = [
        own,
        ...chain(styleOf(own, "rStyle")),
        ...chain(styleOf(paragraph, "pStyle") ?? normal),
        ...chain(styleOf(grid, "tblStyle")),
        defaults,
      ].filter(Boolean);
      const flag = (name) => {
        const set = from.map((properties) => child(properties, name)).find(Boolean);
        return Boolean(set) && on(set);
      };
      if (child(own, "rtl") && on(child(own, "rtl"))) {
        slots.clear();
        slots.add("cs");
      }
      for (const slot of slots) {
        const written = SLOTS[slot];
        for (const properties of from) {
          const fonts = child(properties, "rFonts");
          const theme = attribute(fonts, slot === "cs" ? "cstheme" : `${written}Theme`);
          const script = slot === "ascii" ? "latin" : slot;
          const name = theme ? themed[theme.startsWith("major") ? "major" : "minor"][script] : attribute(fonts, written);
          if (!name) continue;
          found.add(name, flag("b"), flag("i"));
          break;
        }
      }
    }
  }
  const embedded = each(table, "font")
    .filter((font) => each(font, "embedRegular").length)
    .map((font) => attribute(font, "name"));
  return { used: found.list(), embedded };
};

// Each run on a slide has its own font, or the one for its level in its box, the box it fills in on the layout and the
// master, or the master's text styles. With none of those it's the theme's body font.
const powerPoint = async (office) => {
  const slides = office.named(/^ppt\/slides\/slide\d+\.xml$/);
  const parts = new Map();
  const xml = (name) => parts.get(name) ?? parts.set(name, office.xml(name)).get(name);
  const follow = async (part, kind) => {
    const relations = part && (await office.xml(part.replace(/([^/]+)$/, "_rels/$1.rels")));
    const relation = each(relations, "Relationship").find((one) => attribute(one, "Type")?.endsWith(`/${kind}`));
    return relation ? new URL(attribute(relation, "Target"), `https://x/${part}`).pathname.slice(1) : null;
  };
  const holder = (shape) => child(child(child(shape, "nvSpPr"), "nvPr"), "ph");
  const title = (type) => type === "title" || type === "ctrTitle";
  // The box on a layout or master that a slide's box fills in: by its number, or else by its kind.
  const filled = (root, box) => {
    if (!root || !box) return null;
    const [index, type] = [attribute(box, "idx"), attribute(box, "type") ?? "body"];
    const shapes = each(root, "sp").filter(holder);
    const kind = (shape) => attribute(holder(shape), "type") ?? "body";
    return (
      (index && shapes.find((shape) => attribute(holder(shape), "idx") === index)) ||
      shapes.find((shape) => kind(shape) === type || (title(kind(shape)) && title(type))) ||
      null
    );
  };
  const level = (styles, depth) => child(child(styles, `lvl${depth}pPr`), "defRPr");
  const listStyle = (shape) => child(child(shape, "txBody"), "lstStyle");

  const found = new Found();
  for (const name of slides) {
    const slide = await xml(name);
    const layoutName = await follow(name, "slideLayout");
    const masterName = await follow(layoutName, "slideMaster");
    const themeName = await follow(masterName, "theme");
    const [layout, master, theme] = [layoutName && (await xml(layoutName)), masterName && (await xml(masterName)), themeName && (await xml(themeName))];
    const themed = themeFonts(theme);
    const styles = each(master, "txStyles")[0];
    for (const run of [...each(slide, "r"), ...each(slide, "fld")]) {
      const text = child(run, "t")?.textContent ?? "";
      const slots = split(text);
      if (!slots.size) continue;
      const shape = ancestor(run, "sp");
      const box = holder(shape);
      const type = box && (attribute(box, "type") ?? "body");
      const depth = Number(attribute(child(ancestor(run, "p"), "pPr"), "lvl") ?? 0) + 1;
      const kind = !box ? "otherStyle" : title(type) ? "titleStyle" : ["body", "subTitle", "obj"].includes(type) ? "bodyStyle" : "otherStyle";
      const from = [
        child(run, "rPr"),
        ...[shape, filled(layout, box), filled(master, box)].map((one) => level(listStyle(one), depth)),
        level(child(styles, kind), depth),
      ].filter(Boolean);
      const flag = (key) => on({ attributes: [{ localName: "val", value: from.map((one) => attribute(one, key)).find(Boolean) ?? "0" }] });
      for (const slot of slots) {
        const script = slot === "ascii" ? "latin" : slot;
        const face = from.map((one) => attribute(child(one, script), "typeface")).find(Boolean) ?? "+mn";
        found.add(face.startsWith("+") ? themed[face.startsWith("+mj") ? "major" : "minor"][script] : face, flag("b"), flag("i"));
      }
    }
  }
  const presentation = await office.xml("ppt/presentation.xml");
  const embedded = each(presentation, "embeddedFont").map((font) => attribute(child(font, "font"), "typeface"));
  return { used: found.list(), embedded };
};

// The formats of the cells with something in them. A sheet can be huge, so its cells are matched as text.
const excel = async (office) => {
  const [styles, strings] = await office.all(["xl/styles.xml", "xl/sharedStrings.xml"]);
  const fonts = each(each(styles, "fonts")[0], "font");
  const formats = each(each(styles, "cellXfs")[0], "xf");
  const found = new Found();
  const take = (font, name) => {
    const flag = (key) => Boolean(child(font, key)) && on(child(font, key));
    found.add(attribute(child(font, name), "val"), flag("b"), flag("i"));
  };
  const used = new Set();
  for (const sheet of office.named(/^xl\/worksheets\/[^/]+\.xml$/)) {
    for (const [, attributes] of (await office.text(sheet)).matchAll(/<(?:\w+:)?c((?:\s[^<>]*[^<>/])?)>\s*<(?:\w+:)?(?:v|f|is)\b/g)) {
      used.add(Number(attributes.match(/\ss="(\d+)"/)?.[1] ?? 0));
    }
  }
  for (const format of used) take(fonts[Number(attribute(formats[format], "fontId") ?? 0)], "name");
  for (const run of each(strings, "r")) if (child(run, "t")?.textContent.trim()) take(child(run, "rPr"), "rFont");
  return { used: found.list(), embedded: [] };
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
  return { used: [...used].map((name) => ({ name, styles: [] })), embedded: [...embedded], pdf: true };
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
    return { ...found, used: found.used.filter(({ name }) => !carried.has(name)) };
  }
  if (office.named(/^Index\/.*\.iwa$|^Index\.zip$/).length) {
    throw new Unreadable("For Pages, Keynote, and Numbers, open the file and type in the names from its missing-font warning.");
  }
  throw new Unreadable("This isn't a Word, PowerPoint, Excel, or PDF file.");
};
