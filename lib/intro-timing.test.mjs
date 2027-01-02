import { test } from "node:test";
import assert from "node:assert/strict";
import { preloadDelay } from "./intro-timing.ts";

const base = { fresh: true, navigationPath: "/", currentPath: "/", paintStart: 200, now: 700, full: 1600 };

test("fresh load of the same page counts from first paint", () => {
  assert.equal(preloadDelay(base), 1100);
});

test("no time left when hydration ends after the full beat", () => {
  assert.equal(preloadDelay({ ...base, now: 2500 }), 0);
});

test("full beat for replays, client-side visits and missing timing", () => {
  assert.equal(preloadDelay({ ...base, fresh: false }), 1600);
  assert.equal(preloadDelay({ ...base, navigationPath: null }), 1600);
  assert.equal(preloadDelay({ ...base, paintStart: null }), 1600);
  assert.equal(preloadDelay({ ...base, navigationPath: "/contact" }), 1600);
});
