"use client";
import { signOutAction } from "@/app/actions/auth";
import { clearScanData, pendingScans } from "@/lib/scan/storage";

/** Déconnexion : efface les données du scan gardées sur le téléphone (après avertissement s'il reste des scans à envoyer). */
export function SignOutButton() {
  return (
    <form action={signOutAction} onSubmit={async (e) => {
      const n = pendingScans();
      if (n > 0 && !confirm(`${n} scan(s) faits sans internet ne sont pas encore envoyés. Ils seront perdus. Se déconnecter quand même ?`)) {
        e.preventDefault(); return;
      }
      await clearScanData();
    }}>
      <button className="bouton discret">Se déconnecter</button>
    </form>
  );
}
