import { SignupForm } from "./signup-form";
import { publicPageMetadata } from "@/lib/page-metadata";

export const metadata = publicPageMetadata({
  title: "Sign up - AlumniKonneQt",
  description:
    "Create an AlumniKonneQt account as a Mentee seeking guidance or a Mentor offering it, then build your profile and start making introductions.",
  path: "/signup",
});

export default function SignupPage() {
  return <SignupForm previewEnabled={process.env.NODE_ENV === "development"} />;
}
