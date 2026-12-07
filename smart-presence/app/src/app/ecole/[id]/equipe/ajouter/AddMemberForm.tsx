"use client";
import { useActionState } from "react";
import { addMemberAction, type TeamFormState } from "../../../../actions/team";
import { Field, FormError } from "@/components/Field";
import { TempPassword } from "@/components/TempPassword";
import { ROLE_LABELS } from "@/lib/school/labels";
import { ROLE_HELP } from "@/lib/team/roles";

export function AddMemberForm({ school, roles }: { school: { id: string; name: string }; roles: string[] }) {
  const [state, action, pending] = useActionState<TeamFormState, FormData>(addMemberAction, {});
  const err = (f: string) => (state.field === f ? state.error : null);

  if (state.tempPassword) {
    return (
      <div className="carte">
        <p className="fil"><a href={`/ecole/${school.id}`}>{school.name}</a> › <a href={`/ecole/${school.id}/equipe`}>Équipe</a></p>
        <h1>Compte créé</h1>
        <TempPassword password={state.tempPassword} who={state.person}>
          <a className="bouton" href={`/ecole/${school.id}/equipe/ajouter`}>Ajouter une autre personne</a>
          <div className="liens"><a href={`/ecole/${school.id}/equipe`}>Retour à l&apos;équipe</a></div>
        </TempPassword>
      </div>
    );
  }

  if (state.invited) {
    return (
      <div className="carte">
        <p className="fil"><a href={`/ecole/${school.id}`}>{school.name}</a> › <a href={`/ecole/${school.id}/equipe`}>Équipe</a></p>
        <h1>Invitation envoyée</h1>
        <p className="message ok">
          Ce numéro a déjà un compte SMART PRESENCE (la personne travaille sans doute dans une autre école).
        </p>
        <p>
          <strong>{state.invited.fullName}</strong> doit accepter l&apos;invitation depuis son compte. Elle garde son mot de
          passe. Tant qu&apos;elle n&apos;a pas accepté, elle n&apos;a aucun accès à {school.name}. L&apos;invitation est valable 7 jours.
        </p>
        <a className="bouton" href={`/ecole/${school.id}/equipe/ajouter`}>Ajouter une autre personne</a>
        <div className="liens"><a href={`/ecole/${school.id}/equipe`}>Retour à l&apos;équipe</a></div>
      </div>
    );
  }

  const chosen = state.values?.role ?? "enseignant";
  return (
    <form className="carte" action={action} noValidate>
      <p className="fil"><a href={`/ecole/${school.id}`}>{school.name}</a> › <a href={`/ecole/${school.id}/equipe`}>Équipe</a></p>
      <h1>Ajouter une personne</h1>
      <p className="sous-titre">Vous créez son compte. Elle recevra de vous un mot de passe provisoire. Si elle a déjà un compte (autre école), elle recevra une invitation.</p>
      <input type="hidden" name="school" value={school.id} />
      <Field name="fullName" label="Nom complet" placeholder="Ex. : Marie MUKENDI" maxLength={120}
             error={err("fullName")} defaultValue={state.values?.fullName} />
      <Field name="phone" label="Son numéro de téléphone" type="tel" inputMode="tel" placeholder="0812345678"
             help="Il lui servira à se connecter." error={err("phone")} defaultValue={state.values?.phone} />
      <fieldset>
        <legend>Rôle</legend>
        <div className="roles">
          {roles.map((r) => (
            <label key={r}>
              <input type="radio" name="role" value={r} defaultChecked={r === chosen} />
              <span><strong>{ROLE_LABELS[r]}</strong><small>{ROLE_HELP[r]}</small></span>
            </label>
          ))}
        </div>
        {err("role") && <p className="message erreur" role="alert">{err("role")}</p>}
      </fieldset>
      <FormError error={state.field ? null : state.error} />
      <button className="bouton" disabled={pending}>{pending ? "Création…" : "Créer le compte"}</button>
      <div className="liens"><a href={`/ecole/${school.id}/equipe`}>Annuler</a></div>
    </form>
  );
}
