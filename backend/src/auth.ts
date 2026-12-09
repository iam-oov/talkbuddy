import { timingSafeEqual } from "node:crypto";
import type { IncomingMessage } from "node:http";
import { createRemoteJWKSet, jwtVerify } from "jose";
import { DEFAULT_LEARNER_ID } from "./db/repository";

export interface GoogleClaims {
  sub: string;
  email: string;
}

export type GoogleTokenVerifier = (idToken: string) => Promise<GoogleClaims>;

export interface AuthConfig {
  appToken?: string;
  googleWebClientId?: string;
  allowedEmails?: string[];
  verifyGoogleToken?: GoogleTokenVerifier;
}

export type AuthResult =
  | { ok: true; learnerId: string; email: string | null }
  | { ok: false; status: 401 | 403; error: string };

const GOOGLE_JWKS = createRemoteJWKSet(new URL("https://www.googleapis.com/oauth2/v3/certs"));
const GOOGLE_ISSUERS = ["https://accounts.google.com", "accounts.google.com"];

export function createGoogleTokenVerifier(clientId: string): GoogleTokenVerifier {
  return async (idToken: string): Promise<GoogleClaims> => {
    const { payload } = await jwtVerify(idToken, GOOGLE_JWKS, {
      audience: clientId,
      issuer: GOOGLE_ISSUERS,
    });
    const sub = typeof payload.sub === "string" ? payload.sub : "";
    const email = typeof payload.email === "string" ? payload.email.trim().toLowerCase() : "";
    const verified = payload.email_verified === true;
    if (!sub || !email || !verified) {
      throw new Error("invalid_google_claims");
    }
    return { sub, email };
  };
}

export function parseAllowedEmails(raw: string | undefined): string[] {
  return (raw ?? "")
    .split(",")
    .map((entry) => entry.trim().toLowerCase())
    .filter(Boolean);
}

export function extractBearerToken(request: IncomingMessage): string {
  const header = request.headers.authorization ?? "";
  return header.replace(/^Bearer\s+/i, "").trim();
}

export function isAuthorized(request: IncomingMessage, appToken: string | undefined): boolean {
  if (!appToken) return true;
  const presented = Buffer.from(extractBearerToken(request));
  const expected = Buffer.from(appToken);
  return presented.length === expected.length && timingSafeEqual(presented, expected);
}

export async function resolveAuth(request: IncomingMessage, config: AuthConfig): Promise<AuthResult> {
  const hasAppToken = Boolean(config.appToken);
  const hasGoogle = Boolean(config.googleWebClientId);

  if (!hasAppToken && !hasGoogle) {
    return { ok: true, learnerId: DEFAULT_LEARNER_ID, email: null };
  }

  const token = extractBearerToken(request);
  if (!token) {
    return { ok: false, status: 401, error: "unauthorized" };
  }

  if (hasAppToken && isAuthorized(request, config.appToken)) {
    return { ok: true, learnerId: DEFAULT_LEARNER_ID, email: null };
  }

  if (hasGoogle) {
    const verifier = config.verifyGoogleToken ?? createGoogleTokenVerifier(config.googleWebClientId!);
    try {
      const claims = await verifier(token);
      const allowed = config.allowedEmails ?? [];
      if (allowed.length > 0 && !allowed.includes(claims.email)) {
        return { ok: false, status: 403, error: "email_not_allowed" };
      }
      return { ok: true, learnerId: `google:${claims.sub}`, email: claims.email };
    } catch {
      return { ok: false, status: 401, error: "unauthorized" };
    }
  }

  return { ok: false, status: 401, error: "unauthorized" };
}
