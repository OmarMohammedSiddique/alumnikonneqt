import type { MetadataRoute } from "next";
import { SITE_URL } from "@/lib/site";

// Crawlers may read the public pages. The signed-in workspace, sign-in flow
// steps, API routes and local previews hold nothing worth indexing.
export default function robots(): MetadataRoute.Robots {
  return {
    rules: {
      userAgent: "*",
      allow: "/",
      disallow: [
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
      ],
    },
    sitemap: `${SITE_URL}/sitemap.xml`,
  };
}
