// How long the cabin intro's logo panel should still stay up. On a fresh page
// load the logo bands start with the server-rendered HTML, so the panel is
// timed from the first contentful paint, not from hydration. Replays,
// client-side visits and browsers without paint timing get the full beat.
export function preloadDelay({
  fresh,
  navigationPath,
  currentPath,
  paintStart,
  now,
  full,
}: {
  fresh: boolean;
  navigationPath: string | null;
  currentPath: string;
  paintStart: number | null;
  now: number;
  full: number;
}): number {
  if (!fresh || navigationPath === null || paintStart === null || navigationPath !== currentPath) {
    return full;
  }
  return Math.max(0, full - (now - paintStart));
}
