// Every style a font's files hold, in the order the app lists them (Typecask/Specimen.swift): normal width first, then
// upright before italic, then by weight. A variable font's file holds many, each a name for a place on its axes.
export const fontStyles = (faces) => {
  const seen = new Set();
  const styles = faces
    .flatMap((face, file) => {
      if (!face.instances?.length) {
        return [{ name: face.name, file, axes: {}, weight: face.weight, width: 0, italic: face.italic }];
      }
      return face.instances.map(({ name, axes }) => ({
        name,
        file,
        axes,
        weight: axes.wght ?? face.weight,
        width: (axes.wdth ?? 100) - 100,
        italic: "ital" in axes || "slnt" in axes ? (axes.ital ?? 0) >= 0.5 || (axes.slnt ?? 0) !== 0 : face.italic,
      }));
    })
    .filter(({ name, italic }) => {
      // Some fonts give an italic the same name as its upright.
      const key = `${name} ${italic}`;
      return !seen.has(key) && seen.add(key);
    });
  return styles.sort(
    (a, b) =>
      Math.abs(a.width) - Math.abs(b.width) ||
      a.width - b.width ||
      a.italic - b.italic ||
      a.weight - b.weight ||
      a.name.localeCompare(b.name, "en", { numeric: true }),
  );
};

// The one nearest regular, to start with.
export const regular = (styles) =>
  styles.reduce((best, style) => {
    const far = (s) => (s.italic ? 1000 : 0) + Math.abs(s.width) * 10 + Math.abs(s.weight - 400);
    return far(style) < far(best) ? style : best;
  });
