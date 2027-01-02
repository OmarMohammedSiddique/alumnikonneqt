import Link from "next/link";
import { CookieSettingsTrigger } from "@/components/cookie-settings-trigger";
import { publicPageMetadata } from "@/lib/page-metadata";
import { SUPPORT_EMAIL, supportMailto } from "@/lib/site";

export const metadata = publicPageMetadata({
  title: "Prototype privacy information - AlumniKonneQt",
  description:
    "How the AlumniKonneQt prototype handles account and profile details, cookies and local storage, and who to contact with a question about your data.",
  path: "/privacy",
});

export default function PrivacyPage() {
  return <article className="mx-auto grid max-w-3xl gap-5 border bg-card p-5 sm:p-8">
    <h1 className="text-2xl font-medium">Prototype privacy information</h1>
    <p>AlumniKonneQt is an independent academic prototype. It is not an official Kenya Airways service or an operating alumni association.</p>
    <section className="grid gap-2">
      <h2 className="text-lg font-medium">Account and profile information</h2>
      <p>Registration sends your name, email address, password and chosen mentorship role to Supabase Auth. Supabase manages account authentication. Profile information supports mentorship discovery and connections; optional profile pictures are stored in Supabase Storage and can be accessed by signed-in members.</p>
      <p>If you choose Google sign-in, Google and Supabase handle authentication and provide basic account identity details. The app requests only identity, email and profile scopes; it does not request Gmail or Google Drive access.</p>
      <p>Sign-up, sign-in and password-reset forms use Cloudflare Turnstile to block automated abuse. Turnstile evaluates browser and connection signals, such as your IP address, to confirm that a person is submitting the form. It is not used for advertising or cross-site tracking.</p>
      <p>If you choose to fill your profile from a CV, the PDF or Word file is sent to the AlumniKonneQt server, read in memory to suggest profile details, and then discarded. The file is not stored, not added to your profile and not sent to any other service. Only the suggestions you accept and save become part of your profile.</p>
      <p>Mentor matching uses an open-source language model, all-MiniLM-L6-v2. The AlumniKonneQt server downloads the model files from Hugging Face the first time it needs them and keeps a copy while it runs. That download is the only contact with Hugging Face: it comes from the server, not your browser, and contains none of your details. Your profile text is turned into a match profile on the AlumniKonneQt server and is never sent to Hugging Face or any other AI service. The second model shown in the model comparison is stored with the app and needs no download.</p>
      <p>Once a mentorship request is accepted, the objectives and milestones you and the other person add to your mentorship plan are stored with your connection, including target dates and who marked each milestone done and when. Only the two of you can see or change them; moderators and administrators cannot. They are hidden while either of you has blocked the other, and deleted if the connection is removed.</p>
      <p>When something fails, a technical error report (the error message, where in the code it happened, the page path and browser type) is sent to Sentry so the fault can be fixed. Cookies, form contents, request headers and query strings are removed first, and email addresses in error text are masked. Your IP address is not stored, but Sentry records an approximate location (city and country) worked out from the connection when a report arrives. Errors on the server are always reported; errors in your browser are reported only if you accept analytics below.</p>
      <p>Please use test details for prototype evaluation. Do not enter national ID, passport or staff identification numbers in your profile, biography, skills or other free-text fields, or upload identity-document photographs.</p>
    </section>
    <section className="grid gap-2">
      <h2 className="text-lg font-medium">Cookies and local storage</h2>
      <p>AlumniKonneQt uses cookies and browser local storage for operational, functional, and evaluation purposes:</p>
      <ul className="list-disc pl-5 space-y-1.5 text-sm leading-relaxed text-muted-foreground">
        <li><strong className="text-foreground">Strictly Necessary:</strong> Supabase authentication session tokens and security tokens required to keep you signed in securely and protect against cross-site request forgery, as well as preserving your consent decision (<code className="rounded bg-muted px-1 py-0.5 text-xs text-foreground font-mono">alumnikonneqt-cookie-consent</code>).</li>
        <li><strong className="text-foreground">Preferences &amp; Functional:</strong> Local storage used to preserve interface customizations across sessions, including your light or dark appearance preference (<code className="rounded bg-muted px-1 py-0.5 text-xs text-foreground font-mono">alumnikonneqt-theme</code>).</li>
        <li><strong className="text-foreground">Analytics &amp; Usability:</strong> Aggregated, privacy-preserving usage telemetry via Vercel Web Analytics, and page loading speed measurements via Vercel Speed Insights, to measure page navigation and platform stability. Neither sets a cookie. No personal identifiers or individual user data are recorded or shared. The same choice lets your browser send error reports to Sentry when a page fails.</li>
      </ul>
      <p className="mt-1 text-sm">
        Optional functional storage and analytics remain off until you choose them. Rejecting functional storage removes your saved theme; appearance changes still work for the current session. Revoking analytics blocks subsequent events. You can review or change your choices at any time:{" "}
        <CookieSettingsTrigger className="inline-flex font-medium text-primary underline underline-offset-4 hover:text-primary/80" label="Manage cookie & storage settings" />.
      </p>
    </section>
    <section className="grid gap-2">
      <h2 className="text-lg font-medium">Identity verification is not active</h2>
      <p>The membership fields on registration are a disabled design preview. They are not submitted or saved. Registration and email confirmation do not establish airline employment, association membership or verified identity.</p>
    </section>
    <section className="grid gap-2">
      <h2 className="text-lg font-medium">Proposed association privacy notice</h2>
      <blockquote className="border-l-2 border-primary pl-4">Your information is protected under the Data Protection Act and will only be used for alumni association purposes.</blockquote>
      <p>This is proposed wording for a future association-operated service, not a verified assurance about this prototype. A live service must identify its responsible operator and contact, explain its lawful purposes and necessary data, and establish access, correction, deletion, retention, security and incident-handling procedures before relying on this statement.</p>
      <p>Those processes and the hosted safeguards have not been verified here. There is currently no self-service account deletion or data-rights request workflow. A research use also needs its own clear explanation and appropriate permissions; the proposed association-only sentence would not cover an undisclosed research use.</p>
      <a href="https://kdic.go.ke/sites/default/files/2021-07/TheDataProtectionAct__No24of2019.pdf" className="inline-flex min-h-11 items-center font-medium text-primary underline underline-offset-4">Read Kenya’s Data Protection Act, 2019</a>
    </section>
    <section className="grid gap-2">
      <h2 className="text-lg font-medium">Questions and contact</h2>
      <p>Questions about this prototype, or about the information it holds about you, can be sent to <a href={supportMailto("Privacy and data")} className="font-medium text-primary underline underline-offset-4">{SUPPORT_EMAIL}</a>. Messages to that address are passed on by the domain registrar&rsquo;s email forwarding service to the project developer&rsquo;s own mailbox, where the developer reads them. Please do not include passwords or identity documents.</p>
    </section>
    <div className="flex flex-wrap items-center gap-5 border-t border-border pt-4">
      <Link href="/signup" className="inline-flex min-h-11 items-center font-medium text-primary underline underline-offset-4">Back to registration</Link>
      <Link href="/about-developer" className="inline-flex min-h-11 items-center font-medium text-muted-foreground underline underline-offset-4 hover:text-foreground">About Developer</Link>
      <Link href="/contact" className="inline-flex min-h-11 items-center font-medium text-muted-foreground underline underline-offset-4 hover:text-foreground">Contact</Link>
      <CookieSettingsTrigger className="inline-flex min-h-11 items-center font-medium text-muted-foreground underline underline-offset-4 hover:text-foreground" />
    </div>
  </article>;
}
