// The shortlist: fonts' slugs in the order they were added, in this browser's localStorage and nowhere else.
const KEY = "shortlist";
const CHANGED = "shortlistchange";

// Slugs only, whatever a link's # or an old visit left behind.
export const slugs = (list) => [...new Set(list)].filter((slug) => /^[a-z0-9][a-z0-9.-]*$/.test(slug)).slice(0, 200);

// For a browser that won't store anything, as when cookies are blocked: the list lasts as long as the page.
let unstored = null;

export const read = () => {
  if (unstored) return unstored;
  try {
    const kept = JSON.parse(localStorage.getItem(KEY) ?? "[]");
    return Array.isArray(kept) ? slugs(kept.map(String)) : [];
  } catch {
    return [];
  }
};

export const write = (list) => {
  try {
    if (list.length) localStorage.setItem(KEY, JSON.stringify(slugs(list)));
    else localStorage.removeItem(KEY);
  } catch {
    unstored = slugs(list);
  }
  dispatchEvent(new Event(CHANGED));
};

export const toggle = (slug) => {
  const list = read();
  const had = list.includes(slug);
  write(had ? list.filter((other) => other !== slug) : [...list, slug]);
  return !had;
};

// Runs now and whenever the list changes, here or in another tab.
export const watch = (update) => {
  addEventListener(CHANGED, update);
  addEventListener("storage", (event) => {
    if (event.key === KEY || event.key === null) update();
  });
  // A page Safari brings back from its cache is as it was left.
  addEventListener("pageshow", update);
  update();
};
