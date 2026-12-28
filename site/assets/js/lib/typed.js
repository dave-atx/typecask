import { near } from "./near.js";

// Sets a wall's lines in what someone types. A preview holds about fifty glyphs, so a row's whole font loads first,
// as it comes near, and until then the row keeps its sample. Rows name the font in data-w, its size in data-wb,
// and data-wv is the weight to set where its own default isn't regular.
const LARGE = 3e6;

export const wireTyped = (input, rows) => {
  let text = "";
  const paint = (row) => {
    const line = row.querySelector(".spec-line");
    row.sample ??= { text: line.textContent, family: line.style.fontFamily };
    const typed = text && row.whole;
    line.textContent = typed ? text : row.sample.text;
    line.style.fontFamily = typed ? `"${row.whole}", var(--ui)` : row.sample.family;
    line.style.fontVariationSettings = typed && row.dataset.wv ? `"wght" ${row.dataset.wv}` : "";
    if (Number(row.dataset.wb) > LARGE) {
      if (!row.large) {
        row.large = document.createElement("span");
        row.large.textContent = `Too large to type in here, ${(row.dataset.wb / 1e6).toFixed(1)} MB`;
        row.querySelector(".spec-meta").append(row.large);
      }
      row.large.hidden = !text;
    }
  };
  const load = async (row) => {
    if (!row.dataset.w || Number(row.dataset.wb) > LARGE) return;
    const family = `tc-whole-${row.dataset.f}`;
    try {
      document.fonts.add(await new FontFace(family, `url("${row.dataset.w}")`).load());
      row.whole = family;
      paint(row);
    } catch {
      // It keeps its sample.
    }
  };
  let started = false;
  input.addEventListener("input", () => {
    text = input.value.trim();
    if (text && !started) {
      started = true;
      near(rows(), load, "300px 0px");
    }
    rows().forEach(paint);
  });
};
