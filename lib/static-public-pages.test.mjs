import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { hasSessionCookie } from "./session-cookie.ts";

const ROOT = path.resolve(import.meta.dirname, "..");
const read = (file) => fs.readFileSync(path.join(ROOT, file), "utf-8");

test("session cookie hint matches Supabase session cookies only", () => {
  assert.equal(hasSessionCookie("sb-abcd-auth-token=base64-x"), true);
  assert.equal(hasSessionCookie("theme=dark; sb-abcd-auth-token.0=x; sb-abcd-auth-token.1=y"), true);
  assert.equal(hasSessionCookie("sb-abcd-auth-token-code-verifier=x"), false);
  assert.equal(hasSessionCookie("theme=dark"), false);
  assert.equal(hasSessionCookie(""), false);
});

// Reading the user on the server makes these pages dynamic, so every visit
// waits for a function in Dublin and a Supabase call (issue 193).
const STATIC_PUBLIC_FILES = [
  "app/layout.tsx",
  "app/(marketing)/layout.tsx",
  "app/(marketing)/page.tsx",
  "app/(marketing)/contact/page.tsx",
  "app/(marketing)/about-developer/page.tsx",
  "app/(auth)/layout.tsx",
  "app/(auth)/privacy/page.tsx",
  "components/site-header.tsx",
];

test("public pages, their layouts and the shared site header stay static", () => {
  for (const file of STATIC_PUBLIC_FILES) {
    const content = read(file);
    assert.doesNotMatch(content, /getAuthenticatedUser|next\/headers|cookies\(\)/, file);
    assert.doesNotMatch(content, /export default async function|export async function/, file);
  }
});

test("logos are requested near display size and not preloaded", () => {
  const brand = read("components/brand.tsx");
  assert.doesNotMatch(brand, /\bpriority\b|\bpreload\b/);
  assert.equal((brand.match(/sizes=\{sizes\}/g) ?? []).length, 5);
});
