"use client";
import { useActionState, useEffect, useState } from "react";
import { firstPasswordAction, type TeamFormState } from "../actions/team";
import { signOutAction } from "../actions/auth";
import { Field, FormError } from "@/components/Field";
import { RecoveryCodes } from "@/components/RecoveryCodes";

export function FirstPasswordForm({ name }: { name: string }) {
  const [state, action, pending] = useActionState<TeamFormState, FormData>(firstPasswordAction, {});
  const [pw, setPw] = useState("");
  useEffect(() => setPw(""), [state]);
  const err = (f: string) => (state.field === f ? state.error : null);

  if (state.codes) {
    return (
      <div className="carte">
        <span className="etape">Étape 2 sur 2</span>
        <h1>Vos codes de secours</h1>
        <RecoveryCodes codes={state.codes} next={state.next ?? "/accueil"} nextLabel="Continuer" />
      </div>
    );
  }

  return (
    <div className="carte">
      <form action={action} noValidate>
        <span className="etape">Étape 1 sur 2</span>
        <h1>Bienvenue{name ? `, ${name}` : ""}</h1>
        <p className="sous-titre">
          Vous vous êtes connecté avec un mot de passe provisoire. Choisissez maintenant votre propre
          mot de passe : vous seul le connaîtrez, même l&apos;administrateur ne le saura pas.
        </p>
        <div onChange={(e) => { const t = e.target as HTMLInputElement; if (t.name === "password") setPw(t.value); }}>
          <Field name="password" label="Mon nouveau mot de passe" type="password" autoComplete="new-password" minLength={10}
                 help={`Au moins 10 caractères (${[...pw].length}/10). Astuce : une phrase à vous, par exemple trois mots.`}
                 error={err("password")} />
        </div>
        <Field name="confirm" label="Retapez le mot de passe" type="password" autoComplete="new-password" error={err("confirm")} />
        <FormError error={state.field ? null : state.error} />
        <button className="bouton" disabled={pending}>{pending ? "Enregistrement…" : "Enregistrer mon mot de passe"}</button>
      </form>
      <form action={signOutAction}><button className="bouton discret">Se déconnecter</button></form>
    </div>
  );
}
