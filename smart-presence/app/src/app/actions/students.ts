"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { friendlyDbError } from "@/lib/school/errors";
import { checkPhoto, PHOTO_BUCKET } from "@/lib/students/photo";
import { adminClient, sessionClient } from "@/lib/supabase/server";

export type StudentFormState = {
  error?: string | null; ok?: string | null; homonym?: boolean;
  values?: { lastName?: string; postName?: string; firstName?: string };
};

const text = (f: FormData, k: string) => String(f.get(k) ?? "").trim();
const UUID = /^[0-9a-f-]{36}$/;
const SERVER = "Le service est momentanément indisponible. Réessayez dans quelques minutes.";

async function call<T = unknown>(fn: string, args: Record<string, unknown>) {
  const { data, error } = await (await sessionClient()).rpc(fn, args);
  return { data: data as T, error: error ? friendlyDbError(error.message) : null };
}

/** Efface des fichiers photo (après une décision de la base). Une erreur ici n'arrête rien. */
async function removePhotos(paths: (string | null | undefined)[]) {
  const list = paths.filter((p): p is string => !!p);
  if (list.length === 0) return;
  const { error } = await adminClient().storage.from(PHOTO_BUCKET).remove(list);
  if (error) console.error("[photo-effacement]", error.message);
}

function refresh(school: string, student?: string) {
  revalidatePath(`/ecole/${school}`, "layout");
  if (student) revalidatePath(`/ecole/${school}/eleve/${student}`);
}

// ---------------------------------------------------------------------------
export async function addStudentAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const klass = text(f, "class");
  const values = { lastName: text(f, "lastName"), postName: text(f, "postName"), firstName: text(f, "firstName") };
  if (!UUID.test(school) || !UUID.test(klass)) return { error: "Classe inconnue." };
  if (values.lastName.length < 1) return { error: "Écrivez au moins le nom de l'élève.", values };
  if ([values.lastName, values.postName, values.firstName].some((v) => v.length > 60)) {
    return { error: "60 caractères au plus par nom.", values };
  }
  const { error } = await call("add_student", {
    p_class: klass, p_last_name: values.lastName, p_post_name: values.postName || null,
    p_first_name: values.firstName || null, p_confirm_homonym: f.get("homonym") === "oui",
  });
  if (error) return { error, values, homonym: /même nom/.test(error) };
  refresh(school);
  return { ok: `${values.lastName.toUpperCase()} inscrit(e).` };
}

export async function updateNamesAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const student = text(f, "student");
  if (!UUID.test(school) || !UUID.test(student)) return { error: "Élève inconnu." };
  const { error } = await call("update_student_names", {
    p_student: student, p_last_name: text(f, "lastName"), p_post_name: text(f, "postName") || null,
    p_first_name: text(f, "firstName") || null,
  });
  if (error) return { error };
  refresh(school, student);
  return { ok: "Noms corrigés." };
}

export async function moveStudentAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const student = text(f, "student"); const klass = text(f, "class");
  if (!UUID.test(school) || !UUID.test(student) || !UUID.test(klass)) return { error: "Choisissez la nouvelle classe." };
  const { error } = await call("move_student", { p_student: student, p_class: klass });
  if (error) return { error };
  refresh(school, student);
  return { ok: "Classe changée." };
}

export async function setLeftAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const student = text(f, "student"); const left = text(f, "left") === "oui";
  if (!UUID.test(school) || !UUID.test(student)) return { error: "Élève inconnu." };
  const { error } = await call("set_student_left", { p_student: student, p_left: left });
  if (error) return { error };
  refresh(school, student);
  return { ok: left ? "Départ enregistré. Sa carte ne marche plus." : "Retour enregistré." };
}

export async function deleteStudentAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const student = text(f, "student"); const klass = text(f, "class");
  if (!UUID.test(school) || !UUID.test(student)) return { error: "Élève inconnu." };
  const { data, error } = await call<string | null>("delete_student", { p_student: student });
  if (error) return { error };
  await removePhotos([data]);
  refresh(school);
  redirect(UUID.test(klass) ? `/ecole/${school}/classe/${klass}` : `/ecole/${school}`);
}

// ---------------------------------------------------------------------------
export async function recalculateAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school");
  if (!UUID.test(school)) return { error: "École inconnue." };
  const { data, error } = await call<number>("recalculate_school_matricules", { p_school: school });
  if (error) return { error };
  refresh(school);
  return { ok: `Ordre alphabétique refait : ${data} élève(s).` };
}

export async function freezeAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school");
  if (!UUID.test(school)) return { error: "École inconnue." };
  const { error } = await call("freeze_school_matricules", { p_school: school });
  if (error) return { error };
  refresh(school);
  return { ok: "Matricules figés pour l'année. Vous pouvez imprimer les cartes." };
}

// ---------------------------------------------------------------------------
export async function consentAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const student = text(f, "student");
  if (!UUID.test(school) || !UUID.test(student)) return { error: "Élève inconnu." };
  if (f.get("signed") !== "oui") return { error: "Cochez la case : le formulaire d'accord a été signé." };
  const { error } = await call("record_photo_consent", { p_student: student, p_given_by: text(f, "givenBy") });
  if (error) return { error };
  refresh(school, student);
  return { ok: "Accord enregistré. Vous pouvez prendre la photo." };
}

export async function withdrawConsentAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const student = text(f, "student");
  if (!UUID.test(school) || !UUID.test(student)) return { error: "Élève inconnu." };
  const { data, error } = await call<string | null>("withdraw_photo_consent", { p_student: student });
  if (error) return { error };
  await removePhotos([data]);
  refresh(school, student);
  return { ok: "Accord retiré : la photo a été effacée." };
}

export async function uploadPhotoAction(_: StudentFormState, f: FormData): Promise<StudentFormState> {
  const school = text(f, "school"); const student = text(f, "student");
  const file = f.get("photo");
  if (!UUID.test(school) || !UUID.test(student)) return { error: "Élève inconnu." };
  if (!(file instanceof Blob)) return { error: "Aucune photo reçue." };
  const bytes = new Uint8Array(await file.arrayBuffer());
  const bad = checkPhoto(bytes);
  if (bad) return { error: bad };

  // 1. La base vérifie les droits et l'accord, et choisit le chemin du fichier
  const { data: auth, error } = await call<{ upload: string; path: string }>("authorize_photo_upload", { p_student: student });
  if (error) return { error };
  try {
    // 2. Dépôt dans l'espace privé
    const store = adminClient().storage.from(PHOTO_BUCKET);
    const up = await store.upload(auth.path, bytes, { contentType: "image/jpeg", upsert: false });
    if (up.error) throw new Error(up.error.message);
    // 3. La photo devient celle de l'élève ; l'ancienne est effacée
    const { data: old, error: doneErr } = await adminClient().rpc("sp_srv_complete_photo_upload", { p_upload: auth.upload });
    if (doneErr) { await removePhotos([auth.path]); return { error: friendlyDbError(doneErr.message) }; }
    await removePhotos([old as string | null]);
  } catch (e) {
    console.error("[photo-envoi]", e instanceof Error ? e.message : "erreur");
    return { error: SERVER };
  }
  refresh(school, student);
  return { ok: "Photo enregistrée." };
}
