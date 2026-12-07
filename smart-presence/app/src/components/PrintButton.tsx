"use client";
export function PrintButton({ label = "Imprimer" }: { label?: string }) {
  return <button type="button" className="bouton" onClick={() => window.print()}>{label}</button>;
}
