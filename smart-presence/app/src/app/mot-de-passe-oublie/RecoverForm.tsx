"use client";
import { useActionState } from "react";
import { recoverAction, type FormState } from "../actions/auth";
import { Field, FormError } from "@/components/Field";
import { RecoveryCodes } from "@/components/RecoveryCodes";

export function RecoverForm() {
  const [state, action, pending] = useActionState<FormState, FormData>(recoverAction, {});
  const err = (f: string) => (state.field === f ? state.error : null);

  if (state.codes) {
    return (
      <div className="carte">
        <h1>Mot de passe changé</h1>
        <p className="message ok">Vos autres appareils ont été déconnectés. Voici vos 8 nouveaux codes : les anciens ne marchent plus.</p>
        <RecoveryCodes codes={state.codes} next="/connexion" nextLabel="Me connecter" />
      </div>
    );
  }

  return (
    <div className="carte">
      <h1>Mot de passe oublié</h1>
      <p className="sous-titre">Trois solutions, de la plus rapide à la plus longue.</p>
      <ol className="niveaux">
        <li><strong>Un autre administrateur de votre école</strong> peut réinitialiser votre mot de passe.
          C&apos;est pourquoi nous conseillons toujours au moins deux administrateurs.</li>
        <li><strong>Avec un de vos codes de secours</strong> : remplissez le formulaire ci-dessous.</li>
        <li><strong>Par SMART PRESENCE</strong> : envoyez une lettre signée et cachetée du directeur, avec sa pièce d&apos;identité.
          Après vérification, la réinitialisation est faite au bout de 48 heures, et tous les administrateurs sont prévenus.</li>
      </ol>

      <form action={action} noValidate>
        <h2 style={{ fontSize: "1.2rem", marginTop: 24 }}>Avec un code de secours</h2>
        <Field name="phone" label="Numéro de téléphone" type="tel" inputMode="tel" autoComplete="tel"
               placeholder="0812345678" error={err("phone")} defaultValue={state.values?.phone} />
        <Field name="code" label="Un code de secours" placeholder="ABCDE-FGHJK" autoComplete="off"
               help="Chaque code ne sert qu'une fois." error={err("code")} defaultValue={state.values?.code} />
        <Field name="password" label="Nouveau mot de passe" type="password" autoComplete="new-password"
               help="Au moins 10 caractères. Astuce : une phrase à vous." error={err("password")} />
        <Field name="confirm" label="Retapez le nouveau mot de passe" type="password" autoComplete="new-password"
               error={err("confirm")} />
        <FormError error={state.field ? null : state.error} />
        <button className="bouton" disabled={pending}>{pending ? "Vérification…" : "Changer mon mot de passe"}</button>
      </form>
      <div className="liens"><a href="/connexion">Retour à la connexion</a></div>
    </div>
  );
}
