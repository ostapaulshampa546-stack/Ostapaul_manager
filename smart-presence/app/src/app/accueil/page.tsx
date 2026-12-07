import { redirect } from "next/navigation";
import { formatPhone } from "@/lib/security/phone";
import { adminClient, sessionClient } from "@/lib/supabase/server";
import { signOutAction } from "../actions/auth";
import { NewCodes } from "./NewCodes";

export const metadata = { title: "Mon compte — SMART PRESENCE" };
export const dynamic = "force-dynamic";

export default async function Page() {
  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/connexion");
  const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aal?.nextLevel === "aal2" && aal.currentLevel !== "aal2") redirect("/connexion/code");

  const [{ data: profile }, { data: notifications }, { data: codesLeft }] = await Promise.all([
    supabase.from("profiles").select("full_name, phone").eq("user_id", user.id).maybeSingle(),
    supabase.from("notifications").select("id, message, created_at").is("read_at", null)
      .order("created_at", { ascending: false }).limit(10),
    adminClient().rpc("sp_srv_recovery_codes_left", { p_user: user.id }),
  ]);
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

      <button className="bouton" disabled title="Prochaine étape du projet">Créer mon école (bientôt)</button>
      <NewCodes />
      <form action={signOutAction}><button className="bouton discret">Se déconnecter</button></form>
    </div>
  );
}
