// Looks each name in font-names.json up as /missing-fonts/ does, in the built site's own list:
//   node tests/font-names.mjs public
import { readFileSync, readdirSync } from "node:fs";
import { find, index, parts } from "../assets/js/lib/font-names.js";

const js = `${process.argv[2] ?? "public"}/js/`;
const list = readdirSync(js).find((name) => /^font-names\..*json$/.test(name));
const names = index(JSON.parse(readFileSync(js + list, "utf8")));
const cases = JSON.parse(readFileSync(new URL("font-names.json", import.meta.url), "utf8"));
let wrong = 0;
for (const [name, want, family, style] of cases) {
  const split = parts(names, name);
  if (family && (split.family !== family || split.style.join(" ") !== style)) {
    wrong += 1;
    console.error(`${JSON.stringify(name)}: ${split.family}, ${split.style.join(" ")}, not ${family}, ${style}`);
    continue;
  }
  const { free, builtIn, standIn } = find(names, name);
  const got = free ?? builtIn ?? standIn?.u ?? null;
  if (got === want) continue;
  wrong += 1;
  console.error(`${JSON.stringify(name)}: ${got}, not ${want}`);
}
console.log(`${cases.length - wrong} of ${cases.length} names right`);
process.exit(wrong ? 1 : 0);
