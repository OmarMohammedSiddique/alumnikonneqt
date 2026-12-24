// Supabase keeps the session in sb-<project>-auth-token cookies, split into
// .0, .1 and so on when large. The PKCE code verifier cookie is not a session.
const SESSION_COOKIE = /(?:^|;\s*)sb-[^=;]+-auth-token(?:\.\d+)?=/;

export function hasSessionCookie(cookieHeader: string): boolean {
  return SESSION_COOKIE.test(cookieHeader);
}
