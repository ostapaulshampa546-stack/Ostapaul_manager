import { redirect } from "next/navigation";
import { formatPhone } from "@/lib/security/phone";
import { ROLE_LABELS } from "@/lib/school/labels";
import { adminClient, sessionClient } from "@/lib/supabase/server";
import { signOutAction } from "../actions/auth";
import { NewCodes } from "./NewCodes";
import { AnswerInvite } from "@/components/InviteButtons";
import { loadMyInvites } from "@/lib/team/data";

export const metadata = { title: "Mon compte — SMART PRESENCE" };
export const dynamic = "force-dynamic";

export default async function Page() {
  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/connexion");
  const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aal?.nextLevel === "aal2" && aal.currentLevel !== "aal2") redirect("/connexion/code");

  const [{ data: profile }, { data: notifications }, { data: codesLeft }, { data: memberships }, invites] = await Promise.all([
    supabase.from("profiles").select("full_name, phone").eq("user_id", user.id).maybeSingle(),
    supabase.from("notifications").select("id, message, created_at").is("read_at", null)
      .order("created_at", { ascending: false }).limit(10),
    adminClient().rpc("sp_srv_recovery_codes_left", { p_user: user.id }),
    supabase.from("school_members").select("role, school_id, schools(name)").eq("user_id", user.id).eq("active", true),
    loadMyInvites(),
  ]);
  const schools = (memberships ?? []).map((m) => ({
    id: m.school_id, role: m.role,
    name: (Array.isArray(m.schools) ? m.schools[0]?.name : (m.schools as { name?: string } | null)?.name) ?? "École",
  }));
  const ownsThree = schools.filter((s) => s.role === "proprietaire").length >= 3;
  const mfaOn = aal?.currentLevel === "aal2";

  return (
    <div className="carte">
      <h1>Bonjour {profile?.full_name ?? ""}</h1>
      <p className="sous-titre">{profile ? formatPhone(profile.phone) : ""}</p>

      {(notifications ?? []).map((n) => <p key={n.id} className="notif">{n.message}</p>)}

      <div className="ligne"><span>Double authentification</span>
        <strong style={{ color: mfaOn ? "var(--vert)" : "var(--rouge)" }}>{mfaOn ? "Active" : "Non activée"}</strong></div>
      <div className="ligne"><span>Codes de secours restants</span><strong>{codesLeft ?? "?"} / 8</strong></div>

      {!mfaOn && (
        <>
          <p className="message attention">Activez la double authentification : elle est obligatoire pour gérer une école.</p>
          <a className="bouton secondaire" href="/securite/double-authentification">Activer maintenant</a>
        </>
      )}
      {typeof codesLeft === "number" && codesLeft <= 2 && (
        <p className="message attention">Il vous reste peu de codes de secours. Générez-en de nouveaux.</p>
      )}

      {invites.length > 0 && (
        <section className="groupe">
          <h2>Invitations</h2>
          {invites.map((i) => (
            <div key={i.invite_id} className="invitation-recue">
              <p><strong>{i.school_name}</strong> vous invite comme <strong>{ROLE_LABELS[i.role] ?? i.role}</strong>
                {i.invited_by ? <> (de la part de {i.invited_by})</> : null}.</p>
              <p className="aide">Si vous ne connaissez pas cette école, refusez.</p>
              <AnswerInvite invite={i.invite_id} />
            </div>
          ))}
        </section>
      )}
      {schools.length > 0 && (
        <section className="groupe">
          <h2>Mes écoles</h2>
          {schools.map((s) => (
            <a key={s.id} className="classe" href={`/ecole/${s.id}`} style={{ textDecoration: "none" }}>
              <div><strong>{s.name}</strong><small>{ROLE_LABELS[s.role] ?? s.role}</small></div>
              <span aria-hidden="true">›</span>
            </a>
          ))}
        </section>
      )}
      {!ownsThree && (
        <a className="bouton" href={mfaOn ? "/ecole/nouvelle" : "/securite/double-authentification"}>Créer mon école</a>
      )}
      <NewCodes />
      <form action={signOutAction}><button className="bouton discret">Se déconnecter</button></form>
    </div>
  );
}
