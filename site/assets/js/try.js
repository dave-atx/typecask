// Try It Out on a font page: a text box set in the font's own faces, loaded from the release's web fonts
// on R2 only once someone asks, with every named style, a slider for each axis and the ligatures and OpenType features switchable.
import { opposite, switches } from "./lib/features.js";
import { fontStyles, regular } from "./lib/font-styles.js";

(() => {
  const section = document.querySelector(".try");
  if (!section) return;
  const data = JSON.parse(section.querySelector(".try-data").textContent);
  const start = section.querySelector(".try-start");
  const editor = section.querySelector(".try-editor");
  const text = section.querySelector(".try-text");
  const status = section.querySelector(".try-status");
  const style = section.querySelector(".try-style select");
  const size = section.querySelector(".try-size");
  const axes = section.querySelector(".try-axes");
  const ligatures = section.querySelector(".try-liga");
  const features = section.querySelector(".try-features");
  const loads = new Map();
  const styles = fontStyles(data.faces);
  let picked = regular(styles);
  let face = picked.file;
  let variations = {};

  styles.forEach((s, i) => style.add(new Option(s.name, String(i), s === picked, s === picked)));
  style.parentElement.hidden = styles.length < 2;

  // A switch for each feature, and how many are on beside the name of the list, which can be closed over them.
  const offered = switches(data.features ?? [], data.featureNames ?? {});
  const boxes = new Map();
  const on = () => [...boxes].filter(([, box]) => box.checked).map(([tag]) => tag);
  for (const [tag, name] of offered) {
    const label = document.createElement("label");
    const box = document.createElement("input");
    box.type = "checkbox";
    box.addEventListener("change", () => {
      const other = boxes.get(opposite(tag));
      if (box.checked && other) other.checked = false;
      apply();
    });
    boxes.set(tag, box);
    label.append(box, ` ${name}`);
    features.querySelector(".try-feature-list").append(label);
  }
  features.hidden = !offered.length;

  const load = (i) => {
    if (!loads.has(i)) {
      const font = new FontFace(`tc-try-${i}`, `url("${data.base}${data.faces[i].file}")`);
      loads.set(i, font.load().then((loaded) => document.fonts.add(loaded)));
    }
    return loads.get(i);
  };

  const apply = () => {
    text.style.fontFamily = `"tc-try-${face}", var(--ui)`;
    text.style.fontSize = `${size.value}px`;
    text.style.fontVariationSettings =
      Object.entries(variations).map(([tag, value]) => `"${tag}" ${value}`).join(", ") || "normal";
    text.style.fontVariantLigatures = !ligatures || ligatures.checked ? "normal" : "none";
    const picks = on();
    text.style.fontFeatureSettings = picks.map((tag) => `"${tag}"`).join(", ") || "normal";
    features.querySelector("summary").textContent = `OpenType features${picks.length ? ` (${picks.length} on)` : ""}`;
  };

  const showAxes = () => {
    axes.replaceChildren();
    variations = { ...picked.axes };
    for (const axis of data.faces[face].axes) {
      const label = document.createElement("label");
      const input = document.createElement("input");
      const value = document.createElement("output");
      Object.assign(input, {
        type: "range",
        min: axis.min,
        max: axis.max,
        step: axis.max - axis.min > 20 ? 1 : 0.1,
        value: picked.axes[axis.tag] ?? axis.default,
      });
      value.textContent = input.value;
      input.addEventListener("input", () => {
        variations[axis.tag] = value.textContent = input.value;
        apply();
      });
      label.append(`${axis.name} `, input, value);
      axes.append(label);
    }
  };

  const show = async () => {
    status.textContent = "Loading…";
    try {
      await load(face);
      status.textContent = "";
    } catch {
      status.textContent = "The font couldn't be loaded. Try again later.";
    }
    showAxes();
    apply();
  };

  start.addEventListener("click", async () => {
    start.hidden = true;
    editor.hidden = false;
    text.value = data.text;
    await show();
    text.focus({ preventScroll: true });
  });
  style.addEventListener("change", () => {
    picked = styles[Number(style.value)];
    face = picked.file;
    show();
  });
  size.addEventListener("input", apply);
  ligatures?.addEventListener("change", apply);
})();
