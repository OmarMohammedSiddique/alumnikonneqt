import Image from "next/image";
import logoLight from "@/public/images/logo-light.png";
import logoDark from "@/public/images/logo-dark.png";
import logoWhite from "@/public/images/logo-white.png";
import { cn } from "@/lib/utils";

export interface BrandProps {
  className?: string;
  imageClassName?: string;
  tone?: "auto" | "light" | "dark" | "red";
}

export function Brand({ className, imageClassName, tone = "auto" }: BrandProps) {
  const imgClasses = cn("h-11 w-auto max-w-full object-contain", imageClassName);
  // Shown at most 44px tall (about 175px wide), so request that size, not the
  // 847px source. The logo is never the page's largest paint, so it is not
  // preloaded.
  const sizes = "180px";

  return (
    <span className={cn("inline-flex items-center whitespace-nowrap", className)}>
      {tone === "dark" && (
        <Image
          src={logoDark}
          alt=""
          sizes={sizes}
          loading="eager"
          className={imgClasses}
        />
      )}
      {tone === "light" && (
        <Image
          src={logoLight}
          alt=""
          sizes={sizes}
          loading="eager"
          className={imgClasses}
        />
      )}
      {tone === "red" && (
        <Image
          src={logoWhite}
          alt=""
          sizes={sizes}
          loading="eager"
          className={imgClasses}
        />
      )}
      {tone === "auto" && (
        // Left lazy: browsers skip lazy images that are display: none, so only
        // the logo for the active theme is downloaded.
        <>
          <Image
            src={logoLight}
            alt=""
            sizes={sizes}
            className={cn(imgClasses, "dark:hidden")}
          />
          <Image
            src={logoDark}
            alt=""
            sizes={sizes}
            className={cn(imgClasses, "hidden dark:block")}
          />
        </>
      )}
      <span className="sr-only">AlumniKonneQt</span>
    </span>
  );
}

export function PrototypeNotice({ className }: { className?: string }) {
  return (
    <p className={cn("mx-auto max-w-prose text-center text-xs leading-relaxed text-muted-foreground", className)}>
      Independent academic prototype inspired by Kenya Airways. Not an official product or endorsed by the airline.
    </p>
  );
}
