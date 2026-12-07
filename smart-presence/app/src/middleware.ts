import { createServerClient, type CookieOptions } from "@supabase/ssr";

type CookieList = { name: string; value: string; options: CookieOptions }[];
import { NextResponse, type NextRequest } from "next/server";

const DEVICE_COOKIE = "sp_appareil";
const PRIVATE = ["/accueil", "/securite", "/ecole"];

function randomId(): string {
  const b = new Uint8Array(32);
  crypto.getRandomValues(b);
  return Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");
}

export async function middleware(request: NextRequest) {
  let response = NextResponse.next({ request });

  // 1. Identifiant anonyme de l'appareil (limite d'inscriptions par appareil)
  const device = request.cookies.get(DEVICE_COOKIE)?.value;
  const setDevice = (res: NextResponse) => {
    if (!device) {
      res.cookies.set(DEVICE_COOKIE, randomId(), {
        httpOnly: true, secure: true, sameSite: "lax", path: "/", maxAge: 60 * 60 * 24 * 365,
      });
    }
    return res;
  };

  // 2. Session à jour + pages privées
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) return setDevice(response);

  let user = null;
  try {
    const supabase = createServerClient(url, key, {
      cookies: {
        getAll: () => request.cookies.getAll(),
        setAll: (list: CookieList) => {
          for (const c of list) request.cookies.set(c.name, c.value);
          response = NextResponse.next({ request });
          for (const c of list) response.cookies.set(c.name, c.value, c.options);
        },
      },
    });
    user = (await supabase.auth.getUser()).data.user;
  } catch {
    user = null;   // service injoignable : on traite comme non connecté
  }

  if (!user && PRIVATE.some((p) => request.nextUrl.pathname.startsWith(p))) {
    return setDevice(NextResponse.redirect(new URL("/connexion", request.url)));
  }
  return setDevice(response);
}

export const config = {
  matcher: ["/((?!_next/static|_next/image|icone.svg|icon.svg|manifest.webmanifest).*)"],
};
