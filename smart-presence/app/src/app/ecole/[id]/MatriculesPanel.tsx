"use client";
import { useActionState, useState } from "react";
import { freezeAction, recalculateAction, type StudentFormState } from "../../actions/students";
import { FormError } from "@/components/Field";

/** Matricules de l'année : ordre d'arrivée → recalcul alphabétique → gel par le propriétaire. */
export function MatriculesPanel({ schoolId, frozenAt, isOwner, yearLabel }: {
  schoolId: string; frozenAt: string | null; isOwner: boolean; yearLabel: string;
}) {
  const [rec, recRun, recPending] = useActionState<StudentFormState, FormData>(recalculateAction, {});
  const [frz, frzRun, frzPending] = useActionState<StudentFormState, FormData>(freezeAction, {});
  const [open, setOpen] = useState(false);
  if (frozenAt) {
    return (
      <section className="groupe">
        <h2>Matricules {yearLabel}</h2>
        <p className="message ok">Figés le {new Date(frozenAt).toLocaleDateString("fr-FR")}. Un nouvel élève reçoit
          le numéro suivant de sa classe ; un élève qui change de classe garde son matricule.</p>
      </section>
    );
  }
  return (
    <section className="groupe">
      <h2>Matricules {yearLabel}</h2>
      <p className="message info">Provisoires : numérotés dans l&apos;ordre d&apos;inscription. Quand toutes les
        inscriptions sont faites, refaites l&apos;ordre alphabétique, puis le propriétaire les fige avant d&apos;imprimer les cartes.</p>
      <form action={recRun}>
        <input type="hidden" name="school" value={schoolId} />
        <FormError error={rec.error} />{rec.ok && <p className="message ok" role="status">{rec.ok}</p>}
        <button className="bouton secondaire" disabled={recPending}>{recPending ? "Calcul…" : "Refaire l'ordre alphabétique"}</button>
      </form>
      {isOwner && (
        <form action={frzRun}>
          <input type="hidden" name="school" value={schoolId} />
          {!open
            ? <button type="button" className="bouton" onClick={() => setOpen(true)}>Figer les matricules</button>
            : (
              <div className="confirmation">
                <p>L&apos;ordre alphabétique sera refait une dernière fois, puis les matricules ne changeront plus
                  jusqu&apos;à la fin de l&apos;année {yearLabel}. On ne pourra plus supprimer d&apos;élève (seulement « A quitté l&apos;école »).</p>
                <button className="bouton danger" disabled={frzPending}>{frzPending ? "Un instant…" : "Oui, figer pour l'année"}</button>
                <button type="button" className="bouton discret" onClick={() => setOpen(false)}>Annuler</button>
              </div>
            )}
          <FormError error={frz.error} />{frz.ok && <p className="message ok" role="status">{frz.ok}</p>}
        </form>
      )}
    </section>
  );
}
