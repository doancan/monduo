// Deletes the signed-in user's account (FR-007). The only place that holds the Apple key.
import { withSupabase } from "npm:@supabase/server@1.10.0";
import { type AppleConfig, redeem, revoke } from "./apple.ts";
import { deleteAccount } from "./handler.ts";

function secret(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing secret ${name}`);
  return value;
}

const apple = (): AppleConfig => ({
  teamId: secret("APPLE_TEAM_ID"),
  keyId: secret("APPLE_KEY_ID"),
  clientId: secret("APPLE_CLIENT_ID"),
  privateKey: atob(secret("APPLE_PRIVATE_KEY_BASE64")),
});

export default {
  fetch: withSupabase({ auth: "user" }, async (request, context) => {
    if (request.method !== "POST") return new Response(null, { status: 405 });
    const userId = context.userClaims?.id;
    if (!userId) return new Response(null, { status: 401 });
    const body = await request.json().catch(() => ({}));
    const admin = context.supabaseAdmin;

    try {
      return await deleteAccount(userId, body?.appleAuthorizationCode, {
        async appleSubjects(id) {
          const { data, error } = await admin.auth.admin.getUserById(id);
          if (error) throw error;
          return (data.user.identities ?? [])
            .filter((identity) => identity.provider === "apple")
            .map((identity) => String(identity.identity_data?.sub ?? identity.id));
        },
        redeemAppleCode: (code) => redeem(apple(), code),
        revokeApple: (token) => revoke(apple(), token),
        async deleteUser(id) {
          const { error } = await admin.rpc("delete_account", { target: id });
          if (error?.code === "HM002") return "ownerMustTransfer";
          if (error) throw error;
          return "deleted";
        },
        log: (message) => console.error(message),
      });
    } catch (error) {
      // Names and codes only: messages can contain personal data.
      const { name, code } = error as { name?: string; code?: string };
      console.error("Account deletion failed", name, code);
      return Response.json({ error: "unexpected" }, { status: 500 });
    }
  }),
};
