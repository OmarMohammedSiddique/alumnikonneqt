import type { MetadataRoute } from "next";
import { SITE_URL } from "../lib/site.ts";

// Crawlers may read the public pages. The signed-in workspace, sign-in flow
// steps, API routes and local previews hold nothing worth indexing; they are
// protected by sign-in regardless (#147).
export const ROBOTS_DISALLOW = [
  "/api/",
  "/auth/",
  "/discover",
  "/profile",
  "/requests",
  "/admin",
  "/arrival",
  "/demo",
  "/verify-email",
  "/forgot-password",
  "/login/code",
  "/preview/",
];

export default function robots(): MetadataRoute.Robots {
  return {
    rules: { userAgent: "*", allow: "/", disallow: ROBOTS_DISALLOW },
    sitemap: `${SITE_URL}/sitemap.xml`,
  };
}
