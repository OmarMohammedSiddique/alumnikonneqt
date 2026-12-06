"use client";

import Link from "next/link";
import { useSyncExternalStore, type ReactNode } from "react";
import { hasSessionCookie } from "@/lib/session-cookie";

// Reading the Supabase session cookie in the browser lets public pages stay
// static: the server renders the guest version, then signed-in visitors get
// their own links once the page hydrates. This is a hint, not an auth check. The
// proxy and the workspace pages still verify the session, so a stale cookie only
// shows a link that ends at sign in.
const subscribe = () => () => {};

export function useHasSession() {
  return useSyncExternalStore(
    subscribe,
    () => hasSessionCookie(document.cookie),
    () => false,
  );
}

export function MemberLink({
  guestHref,
  memberHref,
  guest,
  member,
  className,
}: {
  guestHref: string;
  memberHref: string;
  guest: ReactNode;
  member: ReactNode;
  className?: string;
}) {
  const signedIn = useHasSession();
  return (
    <Link href={signedIn ? memberHref : guestHref} className={className}>
      {signedIn ? member : guest}
    </Link>
  );
}
