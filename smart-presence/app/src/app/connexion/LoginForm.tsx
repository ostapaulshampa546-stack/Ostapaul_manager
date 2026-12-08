"use client";
import { useActionState } from "react";
import { loginAction, type FormState } from "../actions/auth";
import { Field, FormError } from "@/components/Field";

export function LoginForm() {
  const [state, action, pending] = useActionState<FormState, FormData>(loginAction, {});
  return (
    <form className="carte" action={action} noValidate>
      <h1>Se connecter</h1>
      <p className="sous-titre">Avec votre numéro de téléphone et votre mot de passe.</p>
      <Field name="phone" label="Numéro de téléphone" type="tel" inputMode="tel" autoComplete="tel"
             placeholder="0812345678" error={state.field === "phone" ? state.error : null}
             defaultValue={state.values?.phone} />
      <Field name="password" label="Mot de passe" type="password" autoComplete="current-password" />
      <FormError error={state.field === "phone" ? null : state.error} />
      <button className="bouton" disabled={pending}>{pending ? "Connexion…" : "Se connecter"}</button>
      <div className="liens">
        <a href="/mot-de-passe-oublie">Mot de passe oublié ?</a>
        <a href="/inscription">Créer mon école</a>
      </div>
    </form>
  );
}
