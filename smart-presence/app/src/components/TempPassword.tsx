"use client";
import { useState } from "react";

/** Mot de passe provisoire : affiché UNE SEULE FOIS, à remettre en main propre. */
export function TempPassword({ password, who, children }:
  { password: string; who?: { fullName: string; phone: string }; children?: React.ReactNode }) {
  const [given, setGiven] = useState(false);
  const groups = password.match(/\d{1,4}/g) ?? [password];
  return (
    <div>
      {who && (
        <>
          <div className="ligne"><span>Nom</span><strong>{who.fullName}</strong></div>
          <div className="ligne"><span>Numéro (pour se connecter)</span><strong>{who.phone}</strong></div>
        </>
      )}
      <p className="aide" style={{ marginTop: 16 }}>Mot de passe provisoire</p>
      <p className="provisoire" aria-label={`Mot de passe provisoire : ${password.split("").join(" ")}`}>
        {groups.map((g, i) => <span key={i}>{g}</span>)}
      </p>
      <p className="message attention">
        Donnez ce mot de passe <strong>en main propre</strong> (ou dictez-le). Il ne sera
        <strong> plus jamais affiché</strong> et ne marche que <strong>72 heures</strong>.
        À sa première connexion, la personne devra choisir son propre mot de passe.
      </p>
      <button type="button" className="bouton secondaire" onClick={() => window.print()}>Imprimer</button>
      <label className="case">
        <input type="checkbox" checked={given} onChange={(e) => setGiven(e.target.checked)} />
        J&apos;ai noté ou remis ce mot de passe.
      </label>
      <div style={given ? undefined : { opacity: 0.45, pointerEvents: "none" }} aria-disabled={!given}>{children}</div>
    </div>
  );
}
