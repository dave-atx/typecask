// The orders a wall of fonts can be in, from each row's attributes: the catalog's, and a style's, foundry's, or
// designer's page's. Each is how the status line says it, and how two rows compare. Dates are YYYY-MM-DD, which
// sort as text. A sort is stable, so fonts that tie stay by popularity, as the page arrives.
const number = (name) => (a, b) => Number(a.dataset[name] || 0) - Number(b.dataset[name] || 0);
const text = (name, direction = 1) => (a, b) =>
  a.dataset[name] < b.dataset[name] ? -direction : a.dataset[name] > b.dataset[name] ? direction : 0;

export const orders = {
  popularity: { said: "Most popular first", compare: number("popularity") },
  trending: { said: "Climbing fastest first", compare: number("trending") },
  newest: { said: "Most recently added first", compare: text("added", -1) },
  updated: { said: "Most recently updated first", compare: text("updated", -1) },
  name: { said: "By name", compare: text("name") },
  bytes: { said: "Smallest first", compare: number("bytes") },
};
