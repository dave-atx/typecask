// cf builds the site's Worker (worker/index.js) with Vite, and Vite takes public/, which Hugo has built, as it is:
// `cf deploy ./public` is only for a site with no Worker.
import { cloudflare } from "@cloudflare/vite-plugin";
import { defineConfig } from "vite";

export default defineConfig({ plugins: [cloudflare()] });
