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

export type PendingInvite = { invite_id: string; full_name: string; phone: string; role: string; created_at: string; expires_at: string };

/** Invitations en attente (personnes déjà inscrites dans une autre école). */
export async function loadSchoolInvites(schoolId: string): Promise<PendingInvite[]> {
  const { data } = await (await sessionClient()).rpc("list_school_invites", { p_school: schoolId });
  return (data ?? []) as PendingInvite[];
}

export type MyInvite = { invite_id: string; school_name: string; role: string; invited_by: string | null; created_at: string };

export async function loadMyInvites(): Promise<MyInvite[]> {
  const { data } = await (await sessionClient()).rpc("my_school_invites");
  return (data ?? []) as MyInvite[];
}
