import type { CardSheet, PrintedCard } from "@/app/actions/cards";

/** Recto : école, photo, nom, postnom, prénom, classe, année, matricule (format CR80 : 85,6 × 54 mm). */
export function CardFront({ sheet, card }: { sheet: CardSheet; card: PrintedCard }) {
  return (
    <div className="cr80">
      <div className="cr-bande cr-haut">{sheet.school.toUpperCase()}</div>
      <div className="cr-corps">
        <div className="cr-photo">
          {card.hasPhoto
            // eslint-disable-next-line @next/next/no-img-element
            ? <img src={`/photo/${card.studentId}`} alt="" />
            : <svg viewBox="0 0 84 108" aria-hidden="true"><rect width="84" height="108" fill="#E8F0FB" /><circle cx="42" cy="40" r="18" fill="#1565C0" /><path d="M10 108c2-24 15-36 32-36s30 12 32 36z" fill="#1565C0" /></svg>}
        </div>
        <dl>
          <dt>Nom</dt><dd>{card.lastName}</dd>
          <dt>Postnom</dt><dd>{card.postName ?? "—"}</dd>
          <dt>Prénom</dt><dd>{card.firstName ?? "—"}</dd>
          <dt>Classe</dt><dd>{sheet.classLabel}</dd>
          <dt>Année</dt><dd>{sheet.year}</dd>
          <dt>Matricule</dt><dd className="cr-mat">{card.matricule}</dd>
        </dl>
      </div>
      <div className="cr-bande cr-bas">CARTE D&apos;ÉLÈVE</div>
    </div>
  );
}

/** Verso : le QR seul (jeton aléatoire) et la validité. */
export function CardBack({ sheet, card }: { sheet: CardSheet; card: PrintedCard }) {
  return (
    <div className="cr80 cr-verso">
      <div className="cr-corps">
        <svg className="cr-qr" viewBox={`-2 -2 ${card.qr.size + 4} ${card.qr.size + 4}`} shapeRendering="crispEdges"
             role="img" aria-label="QR de présence">
          <rect x="-2" y="-2" width={card.qr.size + 4} height={card.qr.size + 4} fill="#fff" />
          <path d={card.qr.d} fill="#0B3A6E" />
        </svg>
      </div>
      <div className="cr-bande cr-bas">Valable pour l&apos;année scolaire {sheet.year}</div>
    </div>
  );
}

/**
 * Planches à imprimer.
 * - « a4 » : 10 cartes par page (2 × 5). Les versos sont en miroir pour l'impression recto-verso
 *   (retournement sur le bord long).
 * - « cr80 » : imprimante à cartes, une face par page (recto puis verso de chaque carte).
 */
export function CardSheets({ sheet, format }: { sheet: CardSheet; format: "a4" | "cr80" }) {
  if (format === "cr80") {
    return (
      <div className="planches format-cr80">
        {sheet.cards.map((c) => (
          <div key={c.studentId}>
            <div className="page-cr80"><CardFront sheet={sheet} card={c} /></div>
            <div className="page-cr80"><CardBack sheet={sheet} card={c} /></div>
          </div>
        ))}
      </div>
    );
  }
  const pages: PrintedCard[][] = [];
  for (let i = 0; i < sheet.cards.length; i += 10) pages.push(sheet.cards.slice(i, i + 10));
  return (
    <div className="planches format-a4">
      {pages.map((page, n) => {
        // verso : chaque ligne est inversée (gauche ↔ droite) pour tomber derrière son recto
        const back: (PrintedCard | null)[] = [];
        for (let r = 0; r < 5; r++) {
          const left = page[r * 2] ?? null; const right = page[r * 2 + 1] ?? null;
          if (!left && !right) break;
          back.push(right, left);
        }
        return (
          <div key={n}>
            <div className="page-a4"><p className="page-titre">Recto — page {n + 1}</p>
              <div className="grille">{page.map((c) => <CardFront key={c.studentId} sheet={sheet} card={c} />)}</div></div>
            <div className="page-a4"><p className="page-titre">Verso — page {n + 1}</p>
              <div className="grille">{back.map((c, i) => c
                ? <CardBack key={c.studentId} sheet={sheet} card={c} />
                : <div key={`vide-${i}`} className="cr80 cr-vide" />)}</div></div>
          </div>
        );
      })}
    </div>
  );
}
