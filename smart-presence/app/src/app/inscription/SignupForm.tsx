"use client";
import { useActionState, useEffect, useState } from "react";
import { signupAction, type FormState } from "../actions/auth";
import { Field, FormError } from "@/components/Field";
import { RecoveryCodes } from "@/components/RecoveryCodes";
import { Turnstile } from "@/components/Turnstile";

export function SignupForm() {
  const [state, action, pending] = useActionState<FormState, FormData>(signupAction, {});
  const [pw, setPw] = useState("");
  useEffect(() => setPw(""), [state]);   // le champ est vidé après un refus
  const err = (f: string) => (state.field === f ? state.error : null);

  if (state.codes) {
    return (
      <div className="carte">
        <span className="etape">Étape 2 sur 3</span>
        <h1>Vos codes de secours</h1>
        <RecoveryCodes codes={state.codes} next="/securite/double-authentification" nextLabel="Continuer" />
      </div>
    );
  }

  return (
    <form className="carte" action={action} noValidate>
      <span className="etape">Étape 1 sur 3</span>
      <h1>Créer mon compte</h1>
      <p className="sous-titre">Votre numéro de téléphone et un mot de passe. Aucun e-mail, aucun SMS.</p>

      <Field name="fullName" label="Nom complet" autoComplete="name" placeholder="Ex. : Paul KABONGO"
             error={err("fullName")} maxLength={120} defaultValue={state.values?.fullName} />
      <Field name="phone" label="Numéro de téléphone" type="tel" inputMode="tel" autoComplete="tel"
             placeholder="0812345678" help="Il servira à vous connecter." error={err("phone")}
             defaultValue={state.values?.phone} />
      <div onChange={(e) => { const t = e.target as HTMLInputElement; if (t.name === "password") setPw(t.value); }}>
        <Field name="password" label="Mot de passe" type="password" autoComplete="new-password" minLength={10}
               help={`Au moins 10 caractères (${[...pw].length}/10). Astuce : une phrase à vous, par exemple trois mots.`}
               error={err("password")} />
      </div>
      <Field name="confirm" label="Retapez le mot de passe" type="password" autoComplete="new-password"
             error={err("confirm")} />
      <Turnstile />
      <FormError error={state.field ? null : state.error} />
      <button className="bouton" disabled={pending}>{pending ? "Création…" : "Créer mon compte"}</button>
      <div className="liens"><a href="/connexion">J&apos;ai déjà un compte</a></div>
    </form>
  );
}
