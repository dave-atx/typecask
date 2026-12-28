import { read, toggle, watch } from "./shortlist.js";

const HEART =
  '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 20.5C5.5 15.6 3 12.3 3 8.8 3 6.1 5.1 4 7.7 4c1.7 0 ' +
  '3.3.9 4.3 2.4C13 4.9 14.6 4 16.3 4 18.9 4 21 6.1 21 8.8c0 3.5-2.5 6.8-9 11.7z"/></svg>';
const hearts = new Map();
let watching = false;

const paint = () => {
  const list = new Set(read());
  for (const [button, slug] of hearts) button.setAttribute("aria-pressed", String(list.has(slug)));
};

// Puts a heart in the element for the font it shows, on or off with the shortlist.
export const addHeart = (host, slug, name) => {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "heart";
  button.setAttribute("aria-label", `Shortlist ${name}`);
  button.title = "Shortlist";
  button.innerHTML = HEART;
  button.addEventListener("click", () => toggle(slug));
  hearts.set(button, slug);
  host.append(button);
  if (watching) button.setAttribute("aria-pressed", String(read().includes(slug)));
  else {
    watching = true;
    watch(paint);
  }
};
