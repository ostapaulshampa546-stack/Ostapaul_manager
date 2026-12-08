import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { classLabel, ROLE_LABELS } from "@/lib/school/labels";
import { formatPhone } from "@/lib/security/phone";
import { loadMembers } from "@/lib/team/data";
import { canManageMember, manageableRoles } from "@/lib/team/roles";
import { MemberActions } from "./MemberActions";

export const dynamic = "force-dynamic";
export const metadata = { title: "Membre de l'équipe — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string; user: string }> }) {
  const { id, user } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManage) notFound();
  const team = await loadMembers(id);
  const m = team?.members.find((x) => x.user_id === user);
  if (!team || !m) notFound();
  const isMe = m.user_id === team.me;
  const manage = !isMe && canManageMember(v.role, m.role);
  const manager = m.role === "proprietaire" || m.role === "administrateur";
  const classes = v.classes.map((c) => ({ id: c.id, label: classLabel(c) }));
  const assigned = classes.filter((c) => m.class_ids.includes(c.id));

  return (
    <div className="carte">
      <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › <a href={`/ecole/${id}/equipe`}>Équipe</a></p>
      <h1>{m.full_name}</h1>
      <p className="sous-titre">{ROLE_LABELS[m.role]}{isMe ? " · c'est vous" : ""}{m.active ? "" : " · accès retiré"}</p>
      <div className="ligne"><span>Numéro</span><strong>{formatPhone(m.phone)}</strong></div>
      <div className="ligne"><span>Mot de passe</span>
        <strong>{m.first_login_pending ? "Provisoire (pas encore changé)" : "Choisi par la personne"}</strong></div>
      <div className="ligne"><span>Double authentification</span>
        <strong style={{ color: m.mfa_active ? "var(--vert)" : manager ? "var(--rouge)" : undefined }}>
          {m.mfa_active ? "Active" : manager ? "Non activée (obligatoire)" : "Non activée"}</strong></div>
      {m.role === "enseignant" && (
        <div className="ligne"><span>Classes</span>
          <strong>{assigned.length ? assigned.map((c) => c.label).join(", ") : "Aucune"}</strong></div>
      )}

      {manage
        ? <MemberActions school={id} member={{ id: m.user_id, name: m.full_name, role: m.role, active: m.active,
            mfa: m.mfa_active, classIds: m.class_ids }} roles={manageableRoles(v.role)} classes={classes} />
        : !isMe && <p className="message info">
            {m.role === "proprietaire"
              ? "Le propriétaire ne peut être géré que par SMART PRESENCE (lettre signée)."
              : "Seul le propriétaire peut gérer un administrateur."}</p>}
      <div className="liens"><a href={`/ecole/${id}/equipe`}>Retour à l&apos;équipe</a></div>
    </div>
  );
}
