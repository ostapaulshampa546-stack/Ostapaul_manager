"use client";
import Script from "next/script";

/** Anti-robot Cloudflare Turnstile : ajoute le champ caché « cf-turnstile-response » au formulaire. */
export function Turnstile() {
  const siteKey = process.env.NEXT_PUBLIC_TURNSTILE_SITE_KEY;
  if (!siteKey) return <p className="message attention">Anti-robot non configuré.</p>;
  return (
    <>
      <Script src="https://challenges.cloudflare.com/turnstile/v0/api.js" strategy="afterInteractive" />
      <div className="cf-turnstile" data-sitekey={siteKey} data-language="fr" data-theme="light"
           data-size="flexible" style={{ marginTop: 16, minHeight: 65 }} />
    </>
  );
}
