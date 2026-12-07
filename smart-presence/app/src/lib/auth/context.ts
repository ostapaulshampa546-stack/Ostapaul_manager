import "server-only";
import { cookies, headers } from "next/headers";
import { serverEnv } from "../env";
import { hmacHex } from "../security/secrets";
import type { RequestContext } from "./flows";

export const DEVICE_COOKIE = "sp_appareil";

/** Adresse de la personne (Vercel fournit x-real-ip, non falsifiable). */
async function clientIp(): Promise<string | null> {
  const h = await headers();
  return h.get("x-real-ip") ?? h.get("x-forwarded-for")?.split(",")[0]?.trim() ?? null;
}

export async function requestContext(): Promise<RequestContext> {
  const secret = serverEnv.hmacSecret;
  const device = (await cookies()).get(DEVICE_COOKIE)?.value ?? null;
  const ip = await clientIp();
  return {
    deviceHash: device ? hmacHex("appareil", device, secret) : null,
    ipHash: ip ? hmacHex("adresse", ip, secret) : null,
    ip,
    secret,
  };
}
