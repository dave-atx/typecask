import { bindings, defineConfig } from "cf/config";

// The site is static: Workers serves site/public. Its one script, worker/index.js, counts presses at /count and
// runs for nothing else that's a page.
//
// Deployed by .github/workflows/site.yml with `cf deploy ./public`, once it has built the catalog from
// the shipping app's tag. Needs CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID in the repository's
// Actions secrets.
export default defineConfig({
  worker: {
    name: "typecask-site",
    compatibilityDate: "2026-10-01",
    // typecask.app is the site's address. The custom domain is set in Cloudflare's dashboard; leaving it
    // out here means the deploy token doesn't need zone permissions. There's no workers.dev address, but
    // an uploaded version gets a preview URL there, for a look at an unreleased version (docs/site.md).
    workersDev: false,
    previewUrls: true,
    // Serve Hugo's 404.html with a 404 status for anything that isn't a file.
    assets: { notFoundHandling: "404-page", runWorkerFirst: ["/count"] },
    entrypoint: "./worker/index.js",
    env: {
      ASSETS: bindings.assets(),
      PRESSES: bindings.analyticsEngineDataset({ name: "typecask_presses" }),
    },
  },
});
