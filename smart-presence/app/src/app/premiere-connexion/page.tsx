import { redirect } from "next/navigation";
import { sessionClient } from "@/lib/supabase/server";
import { mustChangePassword } from "@/lib/team/flows";
import { FirstPasswordForm } from "./FirstPasswordForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "Première connexion — SMART PRESENCE" };

export default async function Page() {
  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/connexion");
  if (!mustChangePassword(user.app_metadata)) redirect("/accueil");
  const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aal?.nextLevel === "aal2" && aal.currentLevel !== "aal2") redirect("/connexion/code");
  const { data: profile } = await supabase.from("profiles").select("full_name").eq("user_id", user.id).maybeSingle();
  return <FirstPasswordForm name={profile?.full_name ?? ""} />;
}
