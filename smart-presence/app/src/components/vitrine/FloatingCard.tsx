"use client";
import { useEffect, useState } from "react";
import type { CardSheet } from "@/app/actions/cards";
import { CardBack, CardFront } from "../CardFaces";

/**
 * Carte flottante qui tourne (recto puis verso avec le QR), en CSS 3D : aucune bibliothèque,
 * rien à télécharger en plus. Image fixe (recto et verso côte à côte) si le téléphone est lent,
 * si la connexion est lente ou économisée, ou si la personne a réduit les animations.
 */
export function FloatingCard({ sheet }: { sheet: CardSheet }) {
  const [still, setStill] = useState(false);
  const [paused, setPaused] = useState(false);

  useEffect(() => {
    const nav = navigator as Navigator & {
      deviceMemory?: number; connection?: { saveData?: boolean; effectiveType?: string };
    };
    const slowNet = nav.connection?.saveData || ["slow-2g", "2g"].includes(nav.connection?.effectiveType ?? "");
    const slowPhone = (nav.deviceMemory ?? 4) <= 1 || (nav.hardwareConcurrency ?? 4) <= 2;
    const reduce = matchMedia("(prefers-reduced-motion: reduce)");
    const decide = () => setStill(reduce.matches || !!slowNet || slowPhone);
    decide();
    reduce.addEventListener("change", decide);
    return () => reduce.removeEventListener("change", decide);
  }, []);

  const card = sheet.cards[0]!;
  if (still) {
    return (
      <div className="vitrine-fixe" aria-label="Carte d'élève : recto et verso">
        <CardFront sheet={sheet} card={card} />
        <CardBack sheet={sheet} card={card} />
      </div>
    );
  }
  return (
    <button type="button" className={`vitrine-scene${paused ? " pause" : ""}`} onClick={() => setPaused(!paused)}
            aria-label={paused ? "Faire tourner la carte" : "Arrêter la carte"}>
      <span className="vitrine-flotte">
        <span className="vitrine-carte">
          <span className="vitrine-face"><CardFront sheet={sheet} card={card} /></span>
          <span className="vitrine-face vitrine-dos"><CardBack sheet={sheet} card={card} /></span>
        </span>
      </span>
      <span className="vitrine-ombre" aria-hidden="true" />
    </button>
  );
}
