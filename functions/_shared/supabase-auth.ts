
import * as jose from "jsr:@panva/jose@6";

declare const Deno: any;

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ISSUER = SUPABASE_URL + "/auth/v1";

const JWKS = jose.createRemoteJWKSet(
  new URL(SUPABASE_URL + "/auth/v1/.well-known/jwks.json"),
);

export async function getUserFromRequest(req: Request) {
  const auth = req.headers.get("authorization");
  if (!auth) return null; 

  const [bearer, token] = auth.split(" ");
  if (bearer !== "Bearer") return null;

  try {
    const { payload } = await jose.jwtVerify(token, JWKS, {
      issuer: ISSUER,
    });
    return payload; // contains sub, email, role, etc.
  } catch (err) {
    console.error("JWT Verification failed:", err);
    return null;
  }
}
