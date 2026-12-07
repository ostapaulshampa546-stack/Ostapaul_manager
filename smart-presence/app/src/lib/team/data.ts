import "server-only";
import { sessionClient } from "../supabase/server";

export type Member = {
  user_id: string; full_name: string; phone: string; role: string; active: boolean; created_at: string;
  mfa_active: boolean; first_login_pending: boolean; class_ids: string[];
};

/** Équipe de l'école, lue avec les droits de la personne connectée (propriétaire, administrateurs). */
export async function loadMembers(schoolId: string): Promise<{ members: Member[]; me: string } | null> {
  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return null;
  const { data, error } = await supabase.rpc("list_members", { p_school: schoolId });
  if (error) return null;
  return { members: (data ?? []) as Member[], me: user.id };
}
