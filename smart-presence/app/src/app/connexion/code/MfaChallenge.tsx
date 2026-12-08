"use client";
import { useState } from "react";
import { browserClient } from "@/lib/supabase/browser";
import { FormError } from "@/components/Field";

export function MfaChallenge() {
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [lost, setLost] = useState(false);

  async function verify(form: FormData) {
    const code = String(form.get("code") ?? "").replace(/\s/g, "");
    if (!/^\d{6}$/.test(code)) { setError("Le code a 6 chiffres."); return; }
    setBusy(true); setError(null);
    const supabase = browserClient();
    const { data: factors } = await supabase.auth.mfa.listFactors();
    const factor = factors?.totp.find((f) => f.status === "verified");
    if (!factor) { setBusy(false); window.location.assign("/accueil"); return; }
    const { error: e } = await supabase.auth.mfa.challengeAndVerify({ factorId: factor.id, code });
    setBusy(false);
    if (e) { setError("Code incorrect ou expiré. Tapez le code affiché maintenant dans l'application."); return; }
    window.location.assign("/accueil");
  }

  return (
    <form className="carte" action={verify}>
      <h1>Code de connexion</h1>
      <p className="sous-titre">Ouvrez votre application d&apos;authentification et tapez le code à 6 chiffres de SMART PRESENCE.</p>
      <label htmlFor="code">Code à 6 chiffres</label>
      <input id="code" name="code" inputMode="numeric" autoComplete="one-time-code" maxLength={7} required autoFocus />
      <FormError error={error} />
      <button className="bouton" disabled={busy}>{busy ? "Vérification…" : "Valider"}</button>
      <div className="liens">
        <button type="button" className="bouton discret" onClick={() => setLost((l) => !l)}>J&apos;ai perdu mon téléphone</button>
      </div>
      {lost && (
        <p className="message info">
          Demandez à un autre administrateur de votre école de retirer votre double authentification.
          S&apos;il n&apos;y en a pas, contactez SMART PRESENCE avec une lettre signée et cachetée du directeur
          et sa pièce d&apos;identité. Un code de secours ne suffit pas, pour votre sécurité.
        </p>
      )}
    </form>
  );
}
