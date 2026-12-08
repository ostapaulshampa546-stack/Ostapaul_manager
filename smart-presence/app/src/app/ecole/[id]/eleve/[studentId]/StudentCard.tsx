"use client";
import { useActionState, useState } from "react";
import { printCardsAction, revokeCardAction, type CardFormState } from "../../../../actions/cards";
import { CardSheets } from "@/components/CardFaces";
import { FormError } from "@/components/Field";

/** Carte d'un élève : nouvelle carte (perdue, abîmée…) ou annulation sans réimpression. */
export function StudentCard({ schoolId, studentId, classId, hasCard }: {
  schoolId: string; studentId: string; classId: string; hasCard: boolean;
}) {
  const [printed, print, printing] = useActionState<CardFormState, FormData>(printCardsAction, {});
  const [revoked, revoke, revoking] = useActionState<CardFormState, FormData>(revokeCardAction, {});
  const [format, setFormat] = useState<"a4" | "cr80">("cr80");
  const [mode, setMode] = useState<"" | "nouvelle" | "annuler">("");
  const hidden = (<><input type="hidden" name="school" value={schoolId} /><input type="hidden" name="student" value={studentId} />
    <input type="hidden" name="class" value={classId} /></>);

  if (printed.sheet) {
    return (
      <>
        <div className="ecran">
          <p className="message attention"><strong>Imprimez maintenant</strong> : ce QR ne sera plus affiché.
            L&apos;ancienne carte ne marche plus.</p>
          <button type="button" className="bouton" onClick={() => window.print()}>Imprimer la carte</button>
        </div>
        <CardSheets sheet={printed.sheet} format={format} />
      </>
    );
  }
  return (
    <section className="groupe">
      <h2>Carte</h2>
      {mode === "" && (
        <>
          <button type="button" className="bouton secondaire" onClick={() => setMode("nouvelle")}>
            {hasCard ? "Carte perdue ou abîmée : en imprimer une nouvelle" : "Imprimer sa carte"}</button>
          {hasCard && <button type="button" className="bouton secondaire" onClick={() => setMode("annuler")}>Annuler la carte (sans en refaire)</button>}
        </>
      )}
      {mode === "nouvelle" && (
        <form action={print} className="confirmation">
          {hidden}
          <label htmlFor="reason">Pourquoi ?</label>
          <select id="reason" name="reason" defaultValue={hasCard ? "perdue" : "emission"}>
            {!hasCard && <option value="emission">Première carte</option>}
            <option value="perdue">Carte perdue</option>
            <option value="volee">Carte volée</option>
            <option value="abimee">Carte abîmée</option>
          </select>
          <div className="choix" style={{ marginTop: 10 }}>
            <label><input type="radio" name="format" checked={format === "cr80"} onChange={() => setFormat("cr80")} /><span>Imprimante à cartes</span></label>
            <label><input type="radio" name="format" checked={format === "a4"} onChange={() => setFormat("a4")} /><span>Feuille A4</span></label>
          </div>
          {hasCard && <p>L&apos;ancienne carte sera refusée au scan dès maintenant.</p>}
          <FormError error={printed.error} />
          <button className="bouton" disabled={printing}>{printing ? "Préparation…" : "Préparer la carte"}</button>
          <button type="button" className="bouton discret" onClick={() => setMode("")}>Annuler</button>
        </form>
      )}
      {mode === "annuler" && (
        <form action={revoke} className="confirmation">
          {hidden}
          <label htmlFor="revokeReason">Pourquoi ?</label>
          <select id="revokeReason" name="reason" defaultValue="perdue">
            <option value="perdue">Carte perdue</option>
            <option value="volee">Carte volée</option>
            <option value="abimee">Carte abîmée</option>
          </select>
          <p>La carte sera refusée au scan (« Carte révoquée »). Il faudra en imprimer une nouvelle.</p>
          <FormError error={revoked.error} />
          <button className="bouton danger" disabled={revoking}>{revoking ? "Un instant…" : "Annuler la carte"}</button>
          <button type="button" className="bouton discret" onClick={() => setMode("")}>Retour</button>
        </form>
      )}
      {revoked.ok && <p className="message ok" role="status">{revoked.ok}</p>}
    </section>
  );
}
