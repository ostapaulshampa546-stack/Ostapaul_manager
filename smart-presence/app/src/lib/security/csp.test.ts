import { describe, expect, it } from "vitest";
import { buildCsp, makeNonce } from "./csp";

describe("politique de contenu", () => {
  it("jeton unique à chaque page", () => {
    const a = makeNonce(), b = makeNonce();
    expect(a).not.toBe(b);
    expect(a).toMatch(/^[A-Za-z0-9+/]{22}==$/);
  });
  it("plus de scripts en ligne en production", () => {
    const csp = buildCsp("abc", "https://x.supabase.co", false);
    expect(csp).toContain("script-src 'self' 'nonce-abc' 'strict-dynamic'");
    expect(csp).not.toMatch(/script-src[^;]*unsafe-inline/);
    expect(csp).not.toContain("unsafe-eval");
    expect(csp).toContain("frame-ancestors 'none'");
    expect(csp).toContain("connect-src 'self' https://x.supabase.co");
  });
  it("évaluation permise seulement en développement", () => {
    expect(buildCsp("abc", "", true)).toContain("'unsafe-eval'");
  });
});
