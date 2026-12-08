/**
 * Politique de contenu (CSP) : seuls les scripts portant le jeton unique de la page peuvent s'exécuter
 * (plus de « scripts en ligne » autorisés). Le jeton change à chaque page envoyée.
 */
export function makeNonce(): string {
  const b = new Uint8Array(16);
  crypto.getRandomValues(b);
  return btoa(String.fromCharCode(...b));
}

export function buildCsp(nonce: string, supabaseUrl: string, dev: boolean): string {
  return [
    "default-src 'self'",
    // 'strict-dynamic' : les scripts chargés par un script de confiance (ex. Turnstile) sont admis
    `script-src 'self' 'nonce-${nonce}' 'strict-dynamic'${dev ? " 'unsafe-eval'" : ""}`,
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self'",
    `connect-src 'self' ${supabaseUrl}`.trim(),
    "frame-src https://challenges.cloudflare.com",
    "frame-ancestors 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "object-src 'none'",
    ...(dev ? [] : ["upgrade-insecure-requests"]),
  ].join("; ");
}
