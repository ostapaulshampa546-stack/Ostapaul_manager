"use client";
import { useActionState, useState } from "react";
import { printCardsAction, type CardFormState } from "../../../../../actions/cards";
import { CardSheets } from "@/components/CardFaces";
import { FormError } from "@/components/Field";

export function CardPrinter({ schoolId, classId, label, schoolName, frozen, total, withCard, noPhoto }: {
  schoolId: string; classId: string; label: string; schoolName: string; frozen: boolean;
  total: number; withCard: number; noPhoto: number;
}) {
  const [state, action, pending] = useActionState<CardFormState, FormData>(printCardsAction, {});
  const [format, setFormat] = useState<"a4" | "cr80">("a4");
  const [which, setWhich] = useState<"manquantes" | "toutes">("manquantes");

  if (state.sheet) {
    return (
      <>
        <div className="carte ecran">
          <p className="fil"><a href={`/ecole/${schoolId}/classe/${classId}`}>{label}</a> › Cartes</p>
          <h1>{state.sheet.cards.length} carte(s) prête(s)</h1>
          <p className="message attention">
            <strong>Imprimez maintenant.</strong> Ces QR ne seront plus jamais affichés. Si l&apos;impression échoue,
            revenez à la classe et réimprimez : les cartes de cette série seront alors annulées.
          </p>
          <p className="aide">{format === "a4"
            ? "Papier A4, taille réelle (100 %, sans « ajuster à la page »), recto-verso retourné sur le bord long. Ensuite : découper et plastifier."
            : "Imprimante à cartes : format CR80, recto-verso."}</p>
          <button type="button" className="bouton" onClick={() => window.print()}>Imprimer</button>
          <div className="liens"><a href={`/ecole/${schoolId}/classe/${classId}`}>Retour à la classe</a></div>
        </div>
        <CardSheets sheet={state.sheet} format={format} />
      </>
    );
  }

  return (
    <form className="carte" action={action}>
      <p className="fil"><a href={`/ecole/${schoolId}`}>{schoolName}</a> › <a href={`/ecole/${schoolId}/classe/${classId}`}>{label}</a> › Cartes</p>
      <h1>Imprimer les cartes</h1>
      <p className="sous-titre">{label} · {total} élève(s) · {withCard} avec une carte valide</p>
      {!frozen && <p className="message attention">Le propriétaire doit d&apos;abord <strong>figer les matricules</strong>
        (page de l&apos;école) : ils sont imprimés sur les cartes.</p>}
      {noPhoto > 0 && <p className="message info">{noPhoto} élève(s) sans photo : leur carte aura un dessin à la place.
        L&apos;agent vérifiera alors le nom.</p>}
      <input type="hidden" name="school" value={schoolId} />
      <input type="hidden" name="class" value={classId} />
      <fieldset>
        <legend>Quelles cartes ?</legend>
        <div className="roles">
          <label><input type="radio" name="which" value="manquantes" checked={which === "manquantes"} onChange={() => setWhich("manquantes")} />
            <span><strong>Élèves sans carte ({total - withCard})</strong><small>Les cartes déjà imprimées restent valables.</small></span></label>
          <label><input type="radio" name="which" value="toutes" checked={which === "toutes"} onChange={() => setWhich("toutes")} />
            <span><strong>Toute la classe ({total})</strong><small>Réimpression : toutes les anciennes cartes de la classe ne marcheront plus.</small></span></label>
        </div>
      </fieldset>
      <fieldset>
        <legend>Imprimante</legend>
        <div className="roles">
          <label><input type="radio" name="format" value="a4" checked={format === "a4"} onChange={() => setFormat("a4")} />
            <span><strong>Imprimante ordinaire (A4)</strong><small>10 cartes par feuille, à découper et plastifier.</small></span></label>
          <label><input type="radio" name="format" value="cr80" checked={format === "cr80"} onChange={() => setFormat("cr80")} />
            <span><strong>Imprimante à cartes PVC</strong><small>Une carte par passage, format CR80.</small></span></label>
        </div>
      </fieldset>
      <FormError error={state.error} />
      {state.ok && <p className="message ok" role="status">{state.ok}</p>}
      <button className="bouton" disabled={pending || !frozen || (which === "manquantes" && total - withCard === 0)}>
        {pending ? "Préparation…" : "Préparer les cartes"}</button>
    </form>
  );
}
