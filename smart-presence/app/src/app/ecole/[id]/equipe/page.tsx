import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { ROLE_LABELS } from "@/lib/school/labels";
import { formatPhone } from "@/lib/security/phone";
import { loadMembers } from "@/lib/team/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Équipe — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManage) notFound();
  const team = await loadMembers(id);
  if (!team) notFound();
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
