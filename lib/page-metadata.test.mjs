import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import { publicPageMetadata } from "./page-metadata.ts";

test("public page metadata gives a self canonical and matching share text", () => {
  const meta = publicPageMetadata({ title: "Contact", description: "Write to us.", path: "/contact" });
  assert.equal(meta.alternates.canonical, "/contact");
  assert.equal(meta.openGraph.url, "/contact");
  assert.equal(meta.openGraph.title, "Contact");
  assert.equal(meta.openGraph.description, "Write to us.");
  assert.equal(meta.openGraph.siteName, "AlumniKonneQt");
  assert.equal(meta.twitter.card, "summary_large_image");
  assert.equal(meta.twitter.title, "Contact");
});

test("the root layout sets a base URL but no site-wide canonical", () => {
  const layout = fs.readFileSync(new URL("../app/layout.tsx", import.meta.url), "utf-8");
  assert.match(layout, /metadataBase: new URL\(SITE_URL\)/);
  assert.doesNotMatch(layout, /canonical:/, "a root canonical would point every page at the home page");
});

test("every sitemap page sets its own canonical", () => {
  const sitemap = fs.readFileSync(new URL("../app/sitemap.ts", import.meta.url), "utf-8");
  const paths = JSON.parse(sitemap.match(/PUBLIC_PATHS = (\[.*?\])/)[1]);
  const files = {
    "/": "app/(marketing)/page.tsx",
    "/about-developer": "app/(marketing)/about-developer/page.tsx",
    "/contact": "app/(marketing)/contact/page.tsx",
    "/privacy": "app/(auth)/privacy/page.tsx",
    "/signup": "app/(auth)/signup/page.tsx",
    "/login": "app/(auth)/login/page.tsx",
  };
  for (const p of paths) {
    assert.ok(files[p], `no page file mapped for ${p}`);
    const page = fs.readFileSync(new URL(`../${files[p]}`, import.meta.url), "utf-8");
    assert.match(page, new RegExp(`path: "${p}"`), `${p} must pass its own path to publicPageMetadata`);
  }
});

test("robots.txt keeps the signed-in workspace and flow pages out", () => {
  const robots = fs.readFileSync(new URL("../app/robots.ts", import.meta.url), "utf-8");
  for (const p of ["/api/", "/auth/", "/discover", "/profile", "/requests", "/admin", "/arrival", "/login/code"]) {
    assert.ok(robots.includes(`"${p}"`), `${p} should be disallowed`);
  }
  assert.match(robots, /sitemap: `\$\{SITE_URL\}\/sitemap\.xml`/);
});

test("public pages name the share image, since their openGraph replaces the root one", () => {
  const meta = publicPageMetadata({ title: "Home", description: "Hello.", path: "/" });
  for (const images of [meta.openGraph.images, meta.twitter.images]) {
    assert.match(images[0].url, /^\/opengraph-image\?v=\d+$/);
    assert.equal(images[0].width, 1200);
    assert.equal(images[0].height, 630);
    assert.match(images[0].alt, /not an official Kenya Airways product/);
  }
});
