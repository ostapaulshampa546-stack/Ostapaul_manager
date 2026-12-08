"use client";
import { createBrowserClient } from "@supabase/ssr";

/** Client du navigateur : sert seulement à la double authentification (pas d'écriture en base). */
export function browserClient() {
  return createBrowserClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!);
}
