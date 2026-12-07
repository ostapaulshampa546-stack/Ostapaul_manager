"use client";
import { useState } from "react";

/**
 * Les 8 codes de secours, montrés UNE SEULE FOIS. Ils ne sont gardés nulle part :
 * si la page est fermée, il faudra en générer de nouveaux.
 */
export function RecoveryCodes({ codes, next, nextLabel }: { codes: string[]; next: string; nextLabel: string }) {
  const [noted, setNoted] = useState(false);
  return (
    <div>
      <p className="message attention">
        Notez ces 8 codes sur papier ou imprimez-les, et gardez-les en lieu sûr.
        Ils ne seront <strong>plus jamais affichés</strong>. Chaque code ne sert qu&apos;une fois,
        si vous oubliez votre mot de passe.
      </p>
      <ol className="codes" aria-label="Codes de secours">
        {codes.map((c) => <li key={c}>{c}</li>)}
      </ol>
      <button type="button" className="bouton secondaire" onClick={() => window.print()}>Imprimer les codes</button>
      <label className="case">
        <input type="checkbox" checked={noted} onChange={(e) => setNoted(e.target.checked)} />
        J&apos;ai noté ou imprimé mes 8 codes de secours.
      </label>
      <a className="bouton" href={noted ? next : undefined} aria-disabled={!noted}
         style={noted ? undefined : { opacity: 0.45, pointerEvents: "none" }}>{nextLabel}</a>
    </div>
  );
}
