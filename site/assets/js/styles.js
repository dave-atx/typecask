// Every style on a font's page, each named and set in itself, from the web fonts Try It Out uses. A face loads when
// its line comes near, unless the font is a large one, which waits to be asked.
const section = document.querySelector(".styles");
const LARGE = 5e6;

if (section) {
  const data = JSON.parse(document.querySelector(".try-data").textContent);
  const list = section.querySelector(".styles-list");
  const start = section.querySelector(".styles-start");
  const line = section.dataset.line;
  const total = data.faces.reduce((sum, face) => sum + face.bytes, 0);
  const loads = new Map();

  const load = (face) => {
    if (!loads.has(face.file)) {
      const font = new FontFace(`tc-style-${data.faces.indexOf(face)}`, `url("${data.base}${face.file}")`);
      loads.set(face.file, font.load().then((loaded) => document.fonts.add(loaded)));
    }
    return loads.get(face.file);
  };
  const settings = (axes) => Object.entries(axes).map(([tag, value]) => `"${tag}" ${value}`).join(", ");

  // A line in one style. The line's the same in each, so only its name is read out.
  const row = (face, name, axes = {}) => {
    const item = document.createElement("li");
    const label = document.createElement("span");
    label.className = "style-name";
    label.textContent = name;
    const text = document.createElement("span");
    text.className = "style-line";
    text.setAttribute("aria-hidden", "true");
    text.textContent = line;
    text.style.fontVariationSettings = settings(axes) || "normal";
    item.append(label, text);
    item.face = face;
    item.show = async () => {
      try {
        await load(face);
        text.style.fontFamily = `"tc-style-${data.faces.indexOf(face)}", var(--ui)`;
        item.classList.add("is-loaded");
      } catch {
        label.textContent = `${name} (couldn't be loaded)`;
      }
    };
    return { item, text };
  };

  // A line whose axes are set with sliders, for a variable font.
  const adjustable = (face) => {
    const { item, text } = row(face, face.italic ? "Italic, adjusted" : "Adjusted");
    const axes = Object.fromEntries(face.axes.map((axis) => [axis.tag, axis.default]));
    const sliders = document.createElement("div");
    sliders.className = "try-axes";
    for (const axis of face.axes) {
      const label = document.createElement("label");
      const input = document.createElement("input");
      const value = document.createElement("output");
      const step = axis.max - axis.min > 20 ? 1 : 0.1;
      Object.assign(input, { type: "range", min: axis.min, max: axis.max, step, value: axis.default });
      value.textContent = axis.default;
      input.addEventListener("input", () => {
        axes[axis.tag] = value.textContent = input.value;
        text.style.fontVariationSettings = settings(axes);
      });
      label.append(`${axis.name} `, input, value);
      sliders.append(label);
    }
    item.append(sliders);
    return item;
  };

  const rows = data.faces.flatMap((face) => {
    // A manifest from before web-fonts.py listed named styles has only the face's own name.
    const named = face.instances?.length
      ? face.instances.map((instance) => row(face, instance.name, instance.axes).item)
      : [row(face, face.name).item];
    return face.axes.length ? [...named, adjustable(face)] : named;
  });

  const show = () => {
    start.hidden = true;
    list.replaceChildren(...rows);
    list.hidden = false;
    const near = new IntersectionObserver(
      (seen) => {
        for (const { isIntersecting, target } of seen) {
          if (!isIntersecting) continue;
          near.unobserve(target);
          target.show();
        }
      },
      { rootMargin: "300px 0px" },
    );
    rows.forEach((item) => near.observe(item));
  };

  if (rows.length > 1) {
    section.hidden = false;
    if (total > LARGE) start.addEventListener("click", show);
    else show();
  }
}
