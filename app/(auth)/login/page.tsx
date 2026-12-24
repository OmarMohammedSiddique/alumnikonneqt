import { Suspense } from "react";
import { LoginForm } from "./login-form";
import { LoadingState } from "@/components/ui/loading-state";
import { DemoSwitcher } from "@/components/demo-switcher";
import { listDemoAccounts } from "@/lib/demo-accounts";
import { publicPageMetadata } from "@/lib/page-metadata";

export const metadata = publicPageMetadata({
  title: "Sign in - AlumniKonneQt",
  description:
    "Sign in to AlumniKonneQt to discover Mentors, respond to mentorship requests and manage your connections.",
  path: "/login",
});

export default async function LoginPage() {
  const demoAccounts = await listDemoAccounts();
  return (
    <>
      <Suspense fallback={<LoadingState label="Loading sign-in form" />}>
        <LoginForm previewEnabled={process.env.NODE_ENV === "development"} emailOtpEnabled={process.env.EMAIL_OTP_ENABLED === "true"} accountEmailEnabled={process.env.ACCOUNT_EMAIL_ENABLED === "true"} />
      </Suspense>
      <DemoSwitcher accounts={demoAccounts} variant="panel" />
    </>
  );
}
