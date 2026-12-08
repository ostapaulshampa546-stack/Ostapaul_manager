"use client";
import { useActionState } from "react";
import { closeYearAction, type YearEndState } from "@/app/actions/yearend";

export function CloseYearForm({ schoolId, year, nextYear }: { schoolId: string; year: string; nextYear: string }) {
  const [state, action, pending] = useActionState<YearEndState, FormData>(closeYearAction, {});
  return (
    <form action={action} className="cloture">
      <input type="hidden" name="school" value={schoolId} />
      <p>La clôture fait, en une seule fois :</p>
      <ol>
        <li>les présences de {year} passent en <b>lecture seule</b> ;</li>
        <li>toutes les cartes de {year} <b>expirent</b> (imprimez les nouvelles) ;</li>
        <li>l&apos;année <b>{nextYear}</b> est créée et les élèves passent de classe ;</li>
        <li>les matricules sont <b>recalculés puis figés</b>.</li>
      </ol>
      <fieldset>
        <legend>Les enseignants gardent-ils la classe du même nom (ex. 6PA) ?</legend>
        <div className="choix">
          <label><input type="radio" name="keepTeachers" value="oui" required /><span>Oui</span></label>
          <label><input type="radio" name="keepTeachers" value="non" /><span>Non, je les réattribue</span></label>
        </div>
      </fieldset>
      <label htmlFor="password">Votre mot de passe</label>
      <input id="password" name="password" type="password" autoComplete="current-password" required />
      <label htmlFor="code">Code de double authentification (6 chiffres)</label>
      <input id="code" name="code" inputMode="numeric" autoComplete="one-time-code" maxLength={7} required />
      <label className="case"><input type="checkbox" name="confirm" value="oui" required />
        J&apos;ai compris : la clôture est définitive.</label>
      {state.error && <p className="message erreur" role="alert">{state.error}</p>}
      <button className="bouton danger" disabled={pending}>{pending ? "Clôture en cours…" : `Clôturer l'année ${year}`}</button>
    </form>
  );
}
