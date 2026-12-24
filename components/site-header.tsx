import Link from "next/link";
import { ArrowRight } from "lucide-react";
import { Brand, type BrandProps } from "@/components/brand";
import { HomeLogoLink } from "@/components/home-logo-link";
import { NairobiClock } from "@/components/nairobi-clock";
import { MemberLink } from "@/components/member-link";
import styles from "./site-header.module.css";

const SECTIONS = [
  { href: "/#how-it-works", label: "How it works" },
  { href: "/#community", label: "Community" },
  { href: "/#questions", label: "FAQs" },
];

// One navigation bar for every public page. It continues the bar shown over
// the cabin intro: logo and tagline, the Nairobi clock, then the sections.
export function SiteHeader({
  sticky = false,
  flush = false,
  tone = "auto",
  className = "",
}: {
  sticky?: boolean;
  /** Fill the parent instead of using the page gutter. */
  flush?: boolean;
  /** Logo variant, for pages whose surface does not follow the site theme. */
  tone?: BrandProps["tone"];
  className?: string;
}) {
  return (
    <header className={`${styles.header} ${sticky ? styles.sticky : ""} ${className}`}>
      <div className={`${styles.bar} ${flush ? styles.flush : ""}`}>
        <div className={styles.brand}>
          <HomeLogoLink className={styles.logo}>
            <Brand tone={tone} imageClassName="h-10 sm:h-11" />
          </HomeLogoLink>
          <span className={styles.tagline} aria-hidden="true">Alumni mentorship network</span>
        </div>
        <NairobiClock className={styles.clock} />
        <div className={styles.right}>
          <nav className={styles.sections} aria-label="Main navigation">
            {SECTIONS.map(section => <Link key={section.href} href={section.href}>{section.label}</Link>)}
          </nav>
          <div className={styles.actions}>
            <MemberLink
              guestHref="/login"
              memberHref="/profile"
              className={styles.signIn}
              guest="Sign in"
              member={<span><span className={styles.more}>Your </span>profile</span>}
            />
            <MemberLink
              guestHref="/signup"
              memberHref="/discover"
              className={styles.join}
              guest={<><span>Join<span className={styles.more}> the network</span></span> <ArrowRight size={15} aria-hidden="true" /></>}
              member={<><span><span className={styles.more}>Open </span>workspace</span> <ArrowRight size={15} aria-hidden="true" /></>}
            />
          </div>
        </div>
      </div>
    </header>
  );
}
