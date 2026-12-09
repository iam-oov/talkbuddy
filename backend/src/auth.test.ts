import type { IncomingMessage } from "node:http";
import { describe, expect, it } from "vitest";
import { isAuthorized, parseAllowedEmails, resolveAuth } from "./auth";

const req = (authorization?: string) =>
  ({ headers: authorization ? { authorization } : {} }) as unknown as IncomingMessage;

describe("auth", () => {
  it("allows everything when no APP_TOKEN is configured and checks Bearer when set", () => {
    expect(isAuthorized(req(), undefined)).toBe(true);
    expect(isAuthorized(req(), "secret")).toBe(false);
    expect(isAuthorized(req("Bearer wrong"), "secret")).toBe(false);
    expect(isAuthorized(req("Bearer secret"), "secret")).toBe(true);
  });

  it("verifies Google ID tokens, enforces ALLOWED_EMAILS, and maps sub to per-learner ID", async () => {
    const verifyGoogleToken = async (token: string) => {
      if (token === "osvaldo-jwt") return { sub: "12345", email: "osvaldo.javier14@gmail.com" };
      if (token === "stranger-jwt") return { sub: "99999", email: "stranger@example.com" };
      throw new Error("bad token");
    };

    const config = {
      appToken: "static-dev-token",
      googleWebClientId: "client-id",
      allowedEmails: parseAllowedEmails("osvaldo.javier14@gmail.com, friend@example.com"),
      verifyGoogleToken,
    };

    // Allowed Google user -> isolated learnerId
    expect(await resolveAuth(req("Bearer osvaldo-jwt"), config)).toEqual({
      ok: true,
      learnerId: "google:12345",
      email: "osvaldo.javier14@gmail.com",
    });

    // Google user outside ALLOWED_EMAILS -> 403
    expect(await resolveAuth(req("Bearer stranger-jwt"), config)).toEqual({
      ok: false,
      status: 403,
      error: "email_not_allowed",
    });

    // Invalid token -> 401
    expect(await resolveAuth(req("Bearer bad"), config)).toEqual({
      ok: false,
      status: 401,
      error: "unauthorized",
    });

    // APP_TOKEN fallback still works for local dev / health probes
    expect(await resolveAuth(req("Bearer static-dev-token"), config)).toEqual({
      ok: true,
      learnerId: "default",
      email: null,
    });
  });
});
