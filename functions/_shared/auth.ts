
import * as jose from "jsr:@panva/jose@6";

declare const Deno: any;

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ISSUER = `${SUPABASE_URL}/auth/v1`;

const JWKS = jose.createRemoteJWKSet(
  new URL(`${SUPABASE_URL}/auth/v1/.well-known/jwks.json`)
);

export async function requireUser(req: Request) {
  const auth = req.headers.get("authorization");
  if (!auth) {
    throw new Error("Missing Authorization header");
  }

  const [bearer, token] = auth.split(" ");
  if (bearer !== "Bearer" || !token) {
    throw new Error("Malformed Authorization header");
  }

  const { payload } = await jose.jwtVerify(token, JWKS, {
    issuer: ISSUER,
  });

  if (!payload.sub) {
    throw new Error("JWT missing sub");
  }

  return {
    userId: payload.sub as string,
    email: payload.email as string | undefined,
  };
}
