import { count } from "./count.js";

// The Copy button beside a command, shown only where the clipboard can take it. data-copy is what it copies,
// and data-count the fonts to count it for.
export const wireCopy = (root = document) => {
  if (!navigator.clipboard) return;
  for (const button of root.querySelectorAll("button.copy")) {
    const label = button.textContent;
    let reset;
    button.hidden = false;
    button.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(button.dataset.copy);
        button.textContent = "Copied";
        if (button.dataset.count) count("copy", button.dataset.count);
      } catch {
        button.textContent = "Couldn't copy";
      }
      clearTimeout(reset);
      reset = setTimeout(() => (button.textContent = label), 2000);
    });
  }
};
