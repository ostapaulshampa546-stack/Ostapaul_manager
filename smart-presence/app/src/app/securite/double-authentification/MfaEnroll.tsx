"use client";
import { useEffect, useState } from "react";
import { browserClient } from "@/lib/supabase/browser";
import { FormError } from "@/components/Field";

type Enrolment = { factorId: string; qr: string; secret: string };

export function MfaEnroll() {
  const [enrol, setEnrol] = useState<Enrolment | null>(null);
  const [already, setAlready] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [showSecret, setShowSecret] = useState(false);

  useEffect(() => {
    (async () => {
      const supabase = browserClient();
      const { data: factors, error: e1 } = await supabase.auth.mfa.listFactors();
      if (e1) { setError("Session expirée. Reconnectez-vous."); return; }
      if (factors.totp.some((f) => f.status === "verified")) { setAlready(true); return; }
      for (const f of factors.all.filter((f) => f.factor_type === "totp" && f.status !== "verified")) {
        await supabase.auth.mfa.unenroll({ factorId: f.id });   // essai précédent abandonné
      }
      const { data, error: e2 } = await supabase.auth.mfa.enroll({ factorType: "totp", friendlyName: "SMART PRESENCE" });
      if (e2 || !data) { setError("Impossible de préparer la double authentification. Réessayez."); return; }
      setEnrol({ factorId: data.id, qr: data.totp.qr_code, secret: data.totp.secret });
    })();
  }, []);

  async function verify(form: FormData) {
    if (!enrol) return;
    const code = String(form.get("code") ?? "").replace(/\s/g, "");
    if (!/^\d{6}$/.test(code)) { setError("Le code a 6 chiffres."); return; }
    setBusy(true); setError(null);
    const { error: e } = await browserClient().auth.mfa.challengeAndVerify({ factorId: enrol.factorId, code });
    setBusy(false);
    if (e) { setError("Code incorrect ou expiré. Tapez le code affiché maintenant dans l'application."); return; }
    window.location.assign("/accueil");
  }

  if (already) {
    return (
      <div className="carte">
        <h1>Double authentification active</h1>
        <p className="message ok">Votre compte est déjà protégé.</p>
        <a className="bouton" href="/accueil">Continuer</a>
      </div>
    );
  }

  return (
    <form className="carte" action={verify}>
      <span className="etape">Étape 3 sur 3</span>
      <h1>Protéger votre compte</h1>
      <p className="sous-titre">
        Obligatoire pour le propriétaire et les administrateurs de l&apos;école. Sans SMS : une application sur votre téléphone
        donne un code à 6 chiffres qui change toutes les 30 secondes.
      </p>
      <ol className="niveaux">
        <li>Installez une application gratuite : <strong>Google Authenticator</strong> ou <strong>Microsoft Authenticator</strong>.</li>
        <li>Dans l&apos;application, touchez « + » puis « Scanner un code QR », et scannez le code ci-dessous.</li>
        <li>Tapez le code à 6 chiffres affiché par l&apos;application.</li>
      </ol>
      {enrol ? (
        <>
          <img className="qr" src={enrol.qr} alt="Code QR à scanner avec l'application d'authentification" />
          <button type="button" className="bouton discret" onClick={() => setShowSecret((s) => !s)}>
            {showSecret ? "Masquer la clé" : "Je ne peux pas scanner : afficher la clé"}
          </button>
          {showSecret && <p className="secret" aria-label="Clé à taper dans l'application">{enrol.secret}</p>}
          <label htmlFor="code">Code à 6 chiffres</label>
          <input id="code" name="code" inputMode="numeric" autoComplete="one-time-code" maxLength={7} required />
        </>
      ) : !error && <p className="message info">Préparation…</p>}
      <FormError error={error} />
      <button className="bouton" disabled={!enrol || busy}>{busy ? "Vérification…" : "Activer"}</button>
      <div className="liens"><a href="/accueil">Plus tard</a></div>
    </form>
  );
}
