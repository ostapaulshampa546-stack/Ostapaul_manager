import { redirect } from "next/navigation";
import { sessionClient } from "@/lib/supabase/server";
import { currentStartYear } from "@/lib/school/labels";
import { CreateSchoolForm } from "./CreateSchoolForm";

export const metadata = { title: "Créer mon école — SMART PRESENCE" };
export const dynamic = "force-dynamic";

export default async function Page() {
  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/connexion");
  const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aal?.currentLevel !== "aal2") redirect("/securite/double-authentification");
  return <CreateSchoolForm startYear={currentStartYear()} />;
}
