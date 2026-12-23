import { defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "monduo-site",
    compatibilityDate: "2026-12-23",
    domains: ["monduoapp.com", "www.monduoapp.com"],
    assets: { notFoundHandling: "404-page" },
  },
});
