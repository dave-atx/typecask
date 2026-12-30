// On every page: a heart on each font, and how many are on the shortlist beside its link in the header.
import { addHeart } from "./lib/heart.js";
import { near } from "./lib/near.js";
import { read, watch } from "./lib/shortlist.js";

const title = document.querySelector("[data-heart]");
if (title) addHeart(title, title.dataset.heart, title.dataset.name);
// The catalog has 2,000 rows, so a row gets its heart as it comes near.
near(document.querySelectorAll(".spec-row[data-f], .related-cell[data-f]"), (row) =>
  addHeart(row, row.dataset.f, row.querySelector("b").textContent),
);
// An article's lines, each in a box of its own.
for (const line of document.querySelectorAll(".art-spec[data-f]")) addHeart(line, line.dataset.f, line.dataset.name);

const counter = document.getElementById("shortlist-count");
watch(() => {
  const { length } = read();
  counter.hidden = !length;
  counter.textContent = length;
});
