import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import { getAuthenticatedUser } from "@/lib/supabase/server";
import { DashboardNavigation } from "./dashboard-navigation";
import { CookieSettingsTrigger } from "@/components/cookie-settings-trigger";
import { PrototypeNotice } from "@/components/brand";
import { DemoSwitcher } from "@/components/demo-switcher";
import { demoSwitcherEnabled, listDemoAccounts } from "@/lib/demo-accounts";
import { isFictionalDemoUser } from "@/lib/demo-switcher";

// Signed-in pages redirect visitors without a session, and robots.txt already
// disallows them; this keeps them out of the index if a crawler ever gets in.
export const metadata: Metadata = { robots: { index: false, follow: false } };

export default async function DashboardLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const { supabase, user } = await getAuthenticatedUser();
  if (!user) redirect("/login");

  const showDemoSwitcher = demoSwitcherEnabled() && isFictionalDemoUser(user);
  const [{ data: profile }, demoAccounts] = await Promise.all([
    supabase
      .from("profiles")
      .select("full_name, role")
      .eq("id", user.id)
      .single(),
    showDemoSwitcher ? listDemoAccounts() : Promise.resolve([]),
  ]);

  return (
    <div className="workspace-shell flex min-h-svh flex-col bg-surface">
      <a href="#workspace" className="product-skip">Skip to workspace</a>
      <DashboardNavigation name={profile?.full_name ?? "Your account"} role={profile?.role ?? ""} />
      <main id="workspace" className="workspace-main flex min-w-0 flex-1 flex-col">
        <div className="flex flex-1 flex-col justify-between px-4 py-7 sm:px-6 sm:py-9 lg:px-10">
        <div className="product-page">
          {showDemoSwitcher && <DemoSwitcher accounts={demoAccounts} currentId={user.id} variant="bar" />}
          {children}
        </div>
        <footer className="product-page mt-12 flex flex-wrap items-center justify-between gap-4 border-t border-border pt-6 pb-2 text-xs text-muted-foreground">
          <nav aria-label="Dashboard footer navigation" className="flex flex-wrap items-center gap-4">
            <Link href="/about-developer" className="underline-offset-4 hover:underline">
              About Developer
            </Link>
            <Link href="/privacy" className="underline-offset-4 hover:underline">
              Privacy Policy
            </Link>
            <CookieSettingsTrigger className="underline-offset-4 hover:underline" />
          </nav>
          <PrototypeNotice className="max-w-none basis-full" />
        </footer>
        </div>
      </main>
    </div>
  );
}
