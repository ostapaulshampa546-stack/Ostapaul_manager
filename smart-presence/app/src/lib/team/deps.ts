import "server-only";
import { friendlyDbError } from "../school/errors";
import { adminClient, sessionClient } from "../supabase/server";
import { DbRefusal, type FirstPasswordDeps, type TeamDeps } from "./flows";
import { realDeps } from "../auth/deps";

/** Appel avec le jeton de la personne connectée : la base vérifie ses droits. */
async function asUser<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await (await sessionClient()).rpc(fn, args);
  if (error) throw new DbRefusal(friendlyDbError(error.message));
  return data as T;
}

/** Appel serveur (clé secrète), seulement après une autorisation de la base. */
async function asServer<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await adminClient().rpc(fn, args);
  if (error) throw new Error(`${fn} : ${error.message}`);
  return data as T;
}

export function realTeamDeps(): TeamDeps {
  return {
    authorizeNewMember: (school, phone, fullName, role) =>
      asUser("authorize_new_member", { p_school: school, p_phone: phone, p_full_name: fullName, p_role: role }),
    inviteExistingMember: (school, phone, fullName, role) =>
      asUser("invite_existing_member", { p_school: school, p_phone: phone, p_full_name: fullName, p_role: role }),
    authorizePasswordReset: (school, target) =>
      asUser("authorize_member_password_reset", { p_school: school, p_target: target }),
    authorizeMfaReset: (school, target) =>
      asUser("authorize_member_mfa_reset", { p_school: school, p_target: target }),
    inviteDetails: (invite) => asServer("sp_srv_invite_details", { p_invite: invite }),
    createAuthUser: async (loginId, password, meta) => {
      const { data, error } = await adminClient().auth.admin.createUser({
        email: loginId, password, email_confirm: true, app_metadata: meta,
      });
      if (error || !data.user) throw new Error(error?.message ?? "création impossible");
      return data.user.id;
    },
    deleteAuthUser: async (userId) => { await adminClient().auth.admin.deleteUser(userId); },
    createProfile: async (userId, phone, fullName, hashes) => {
      await asServer("sp_srv_create_profile", { p_user: userId, p_phone: phone, p_full_name: fullName, p_code_hashes: hashes });
    },
    completeNewMember: async (invite, userId) => {
      await asServer("sp_srv_complete_new_member", { p_invite: invite, p_user: userId });
    },
    level1ResetTarget: (reset) => asServer("sp_srv_level1_reset_target", { p_reset: reset }),
    setTempPassword: async (userId, password, meta) => {
      const { error } = await adminClient().auth.admin.updateUserById(userId, { password, app_metadata: meta });
      if (error) throw new Error(error.message);
    },
    completePasswordReset: async (reset) => { await asServer("sp_srv_complete_password_reset", { p_reset: reset }); },
    revokeSessions: async (userId) => { await asServer("sp_srv_revoke_sessions", { p_user: userId }); },
    completeMfaReset: async (reset) => { await asServer("sp_srv_complete_mfa_reset", { p_reset: reset }); },
  };
}

export function realFirstPasswordDeps(): FirstPasswordDeps {
  const auth = realDeps();
  return {
    setPassword: auth.setPassword,
    replaceRecoveryCodes: auth.replaceRecoveryCodes,
    recordFirstPassword: async (userId) => { await asServer("sp_srv_record_first_password", { p_user: userId }); },
  };
}
