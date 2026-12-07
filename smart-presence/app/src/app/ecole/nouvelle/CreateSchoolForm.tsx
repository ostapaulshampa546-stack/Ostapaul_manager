"use client";
import { useActionState, useState } from "react";
import { createSchoolAction, type SchoolFormState } from "../../actions/school";
import { FormError } from "@/components/Field";
import { yearLabel } from "@/lib/school/labels";

export function CreateSchoolForm({ startYear }: { startYear: number }) {
  const [state, action, pending] = useActionState<SchoolFormState, FormData>(createSchoolAction, {});
  const [year, setYear] = useState(startYear);
  return (
    <form className="carte" action={action}>
      <h1>Créer mon école</h1>
      <p className="sous-titre">Vous en serez le propriétaire. Vous pourrez ajouter votre équipe ensuite.</p>
      <label htmlFor="name">Nom de l&apos;école</label>
      <input id="name" name="name" type="text" required maxLength={120} placeholder="Ex. : Complexe scolaire Les Étoiles" />

      <label htmlFor="startYear">Année scolaire</label>
      <select id="startYear" name="startYear" value={year} onChange={(e) => setYear(Number(e.target.value))}>
        {[startYear, startYear + 1].map((y) => <option key={y} value={y}>{yearLabel(y)}</option>)}
      </select>

      <label htmlFor="startsOn">Début de l&apos;année</label>
      <input id="startsOn" name="startsOn" type="date" key={`d${year}`} defaultValue={`${year}-09-01`} />
      <label htmlFor="endsOn">Fin de l&apos;année (les cartes expirent ce jour-là)</label>
      <input id="endsOn" name="endsOn" type="date" key={`f${year}`} defaultValue={`${year + 1}-07-02`} />

      <fieldset>
        <legend>Heure de référence</legend>
        <div className="choix">
          <label><input type="radio" name="timezone" value="Africa/Kinshasa" defaultChecked /><span>Kinshasa (ouest)</span></label>
          <label><input type="radio" name="timezone" value="Africa/Lubumbashi" /><span>Lubumbashi (est)</span></label>
        </div>
        <p className="aide">L&apos;est du pays a une heure d&apos;avance : cela compte pour l&apos;heure de début des cours.</p>
      </fieldset>

      <FormError error={state.error} />
      <button className="bouton" disabled={pending}>{pending ? "Création…" : "Créer l'école"}</button>
      <div className="liens"><a href="/accueil">Annuler</a></div>
    </form>
  );
}
