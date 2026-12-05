import type { MetadataRoute } from "next";
import { SITE_URL } from "@/lib/site";

// Indexable public pages only. No lastModified: the pages carry no reliable
// edit dates, and a guessed date is worse than none.
const PUBLIC_PATHS = ["/", "/about-developer", "/contact", "/privacy", "/signup", "/login"];

export default function sitemap(): MetadataRoute.Sitemap {
  return PUBLIC_PATHS.map((path) => ({ url: new URL(path, SITE_URL).toString() }));
}
