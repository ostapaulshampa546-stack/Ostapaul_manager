"use client";
import { useActionState } from "react";
import { answerInviteAction, cancelInviteAction, type TeamFormState } from "@/app/actions/team";

/** Accepter / refuser une invitation (page « Mon compte ») */
export function AnswerInvite({ invite }: { invite: string }) {
  const [state, action, pending] = useActionState<TeamFormState, FormData>(answerInviteAction, {});
  if (state.ok) return <p className="message ok">{state.ok}</p>;
  return (
    <form action={action} className="choix-invitation">
      <input type="hidden" name="invite" value={invite} />
      {state.error && <p className="message erreur" role="alert">{state.error}</p>}
      <button className="bouton" name="answer" value="oui" disabled={pending}>Accepter</button>
      <button className="bouton discret" name="answer" value="non" disabled={pending}>Refuser</button>
    </form>
  );
}

/** Annuler une invitation en attente (page « Équipe ») */
export function CancelInvite({ school, invite }: { school: string; invite: string }) {
  const [state, action, pending] = useActionState<TeamFormState, FormData>(cancelInviteAction, {});
  return (
    <form action={action}>
      <input type="hidden" name="school" value={school} />
      <input type="hidden" name="invite" value={invite} />
      {state.error && <p className="message erreur" role="alert">{state.error}</p>}
      <button className="bouton discret petit" disabled={pending} aria-label="Annuler l'invitation">Annuler</button>
    </form>
  );
}
