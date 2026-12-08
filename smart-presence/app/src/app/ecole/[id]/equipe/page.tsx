import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { ROLE_LABELS } from "@/lib/school/labels";
import { formatPhone } from "@/lib/security/phone";
import { loadMembers, loadSchoolInvites } from "@/lib/team/data";
import { CancelInvite } from "@/components/InviteButtons";

export const dynamic = "force-dynamic";
export const metadata = { title: "Équipe — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManage) notFound();
  const team = await loadMembers(id);
  if (!team) notFound();
  const invites = await loadSchoolInvites(id);
  const active = team.members.filter((m) => m.active);
  const inactive = team.members.filter((m) => !m.active);

  const row = (m: (typeof team.members)[number]) => (
    <a key={m.user_id} className="classe" href={`/ecole/${id}/equipe/${m.user_id}`} style={{ textDecoration: "none" }}>
      <div>
        <strong>{m.full_name}{m.user_id === team.me ? " (vous)" : ""}</strong>
        <small>{ROLE_LABELS[m.role] ?? m.role} · {formatPhone(m.phone)}</small>
        {m.first_login_pending && <small className="pastille attente">Première connexion en attente</small>}
        {!m.first_login_pending && (m.role === "proprietaire" || m.role === "administrateur") && !m.mfa_active
          && <small className="pastille attente">Double authentification non activée</small>}
      </div>
      <span aria-hidden="true">›</span>
    </a>
  );

  return (
    <div className="carte">
      <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › Équipe</p>
      <h1>Équipe</h1>
      <p className="sous-titre">{active.length} personne(s) ont accès à l&apos;école.</p>
      <a className="bouton" href={`/ecole/${id}/equipe/ajouter`}>Ajouter une personne</a>
      <section className="groupe">{active.map(row)}</section>
      {invites.length > 0 && (
        <section className="groupe">
          <h2>Invitations en attente</h2>
          <p className="aide">Ces personnes ont déjà un compte (autre école). Elles doivent accepter depuis leur compte.</p>
          {invites.map((i) => (
            <div key={i.invite_id} className="classe invitation">
              <div>
                <strong>{i.full_name}</strong>
                <small>{ROLE_LABELS[i.role] ?? i.role} · {formatPhone(i.phone)}</small>
                <small className="pastille attente">
                  Valable jusqu&apos;au {new Date(i.expires_at).toLocaleDateString("fr-FR", { timeZone: "Africa/Kinshasa" })}
                </small>
              </div>
              <CancelInvite school={id} invite={i.invite_id} />
            </div>
          ))}
        </section>
      )}
      {inactive.length > 0 && (
        <section className="groupe">
          <h2>Accès retiré</h2>
          {inactive.map(row)}
        </section>
      )}
      <div className="liens"><a href={`/ecole/${id}`}>Retour à l&apos;école</a></div>
    </div>
  );
}
