"use client";
import { useActionState, useState } from "react";
import {
  changeRoleAction, resetMfaAction, resetPasswordAction, setActiveAction, teacherClassesAction, type TeamFormState,
} from "../../../../actions/team";
import { FormError } from "@/components/Field";
import { TempPassword } from "@/components/TempPassword";
import { ROLE_LABELS } from "@/lib/school/labels";

type Member = { id: string; name: string; role: string; active: boolean; mfa: boolean; classIds: string[] };
type Action = (s: TeamFormState, f: FormData) => Promise<TeamFormState>;

function Result({ state }: { state: TeamFormState }) {
  return (
    <>
      <FormError error={state.error} />
      {state.ok && <p className="message ok" role="status">{state.ok}</p>}
    </>
  );
}

/** Action sensible : un premier appui montre l'explication, un second confirme. */
function Confirmed({ school, member, action, label, explain, confirmLabel, extra }: {
  school: string; member: string; action: Action; label: string; explain: string; confirmLabel: string;
  extra?: Record<string, string>;
}) {
  const [state, run, pending] = useActionState<TeamFormState, FormData>(action, {});
  const [open, setOpen] = useState(false);
  if (state.tempPassword) return <TempPassword password={state.tempPassword} />;
  return (
    <form action={run} onSubmit={() => setOpen(false)}>
      <input type="hidden" name="school" value={school} />
      <input type="hidden" name="user" value={member} />
      {Object.entries(extra ?? {}).map(([k, v]) => <input key={k} type="hidden" name={k} value={v} />)}
      {!open
        ? <button type="button" className="bouton secondaire" onClick={() => setOpen(true)}>{label}</button>
        : (
          <div className="confirmation">
            <p>{explain}</p>
            <button className="bouton danger" disabled={pending}>{pending ? "Un instant…" : confirmLabel}</button>
            <button type="button" className="bouton discret" onClick={() => setOpen(false)}>Annuler</button>
          </div>
        )}
      <Result state={state} />
    </form>
  );
}

export function MemberActions({ school, member, roles, classes }: {
  school: string; member: Member; roles: string[]; classes: { id: string; label: string }[];
}) {
  const [roleState, roleRun, rolePending] = useActionState<TeamFormState, FormData>(changeRoleAction, {});
  const [clsState, clsRun, clsPending] = useActionState<TeamFormState, FormData>(teacherClassesAction, {});
  const hidden = (<><input type="hidden" name="school" value={school} /><input type="hidden" name="user" value={member.id} /></>);

  return (
    <>
      {member.active && (
        <section className="groupe">
          <h2>Rôle</h2>
          <form action={roleRun}>
            {hidden}
            <div className="choix">
              {roles.map((r) => (
                <label key={r}><input type="radio" name="role" value={r} defaultChecked={r === member.role} /><span>{ROLE_LABELS[r]}</span></label>
              ))}
            </div>
            <Result state={roleState} />
            <button className="bouton secondaire" disabled={rolePending}>{rolePending ? "Enregistrement…" : "Changer le rôle"}</button>
          </form>
        </section>
      )}

      {member.active && member.role === "enseignant" && (
        <section className="groupe">
          <h2>Ses classes</h2>
          {classes.length === 0
            ? <p className="message info">Aucune classe créée pour l&apos;instant.</p>
            : (
              <form action={clsRun}>
                {hidden}
                <div className="choix">
                  {classes.map((c) => (
                    <label key={c.id}><input type="checkbox" name="class" value={c.id} defaultChecked={member.classIds.includes(c.id)} /><span>{c.label}</span></label>
                  ))}
                </div>
                <p className="aide">L&apos;enseignant ne verra que les présences de ces classes.</p>
                <Result state={clsState} />
                <button className="bouton secondaire" disabled={clsPending}>{clsPending ? "Enregistrement…" : "Enregistrer les classes"}</button>
              </form>
            )}
        </section>
      )}

      <section className="groupe">
        <h2>Accès</h2>
        {member.active && (
          <Confirmed school={school} member={member.id} action={resetPasswordAction} label="Mot de passe oublié"
            explain={`Un nouveau mot de passe provisoire sera créé pour ${member.name}. L'ancien ne marchera plus et ses appareils seront déconnectés. La personne et les administrateurs seront prévenus.`}
            confirmLabel="Créer un mot de passe provisoire" />
        )}
        {member.active && member.mfa && (
          <Confirmed school={school} member={member.id} action={resetMfaAction} label="Téléphone perdu : retirer la double authentification"
            explain={`À faire seulement si ${member.name} a perdu son téléphone. Ses appareils seront déconnectés ; elle devra activer de nouveau la double authentification. C'est inscrit au journal.`}
            confirmLabel="Retirer la double authentification" />
        )}
        {member.active
          ? <Confirmed school={school} member={member.id} action={setActiveAction} extra={{ active: "non" }} label="Retirer l'accès à l'école"
              explain={`${member.name} ne pourra plus rien voir ni faire dans cette école. Son compte et l'historique sont gardés ; vous pourrez rétablir l'accès.`}
              confirmLabel="Retirer l'accès" />
          : <Confirmed school={school} member={member.id} action={setActiveAction} extra={{ active: "oui" }} label="Rétablir l'accès"
              explain={`${member.name} retrouvera son rôle (${ROLE_LABELS[member.role]}).`} confirmLabel="Rétablir l'accès" />}
      </section>
    </>
  );
}
