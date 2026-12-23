import type { AppleGrant } from "./apple.ts";

export type Dependencies = {
  /** Apple's identifiers for the user; empty when they only use email. */
  appleSubjects(userId: string): Promise<string[]>;
  redeemAppleCode(code: string): Promise<AppleGrant | null>;
  revokeApple(refreshToken: string): Promise<void>;
  deleteUser(userId: string): Promise<"deleted" | "ownerMustTransfer">;
  log(message: string): void;
};

const REVOKE_ATTEMPTS = 3;

const refuse = (error: string) => Response.json({ error }, { status: 409 });

/**
 * Order matters. The Apple code is redeemed first, so a failure leaves the account intact and the
 * user can retry. Access is revoked last, so a refused deletion does not break the user's sign-in.
 */
export async function deleteAccount(
  userId: string,
  appleCode: unknown,
  dependencies: Dependencies,
): Promise<Response> {
  const subjects = await dependencies.appleSubjects(userId);
  let grant: AppleGrant | null = null;
  if (subjects.length > 0) {
    if (typeof appleCode !== "string" || appleCode === "") {
      return refuse("apple_confirmation_required");
    }
    grant = await dependencies.redeemAppleCode(appleCode);
    // A code from another Apple Account must not confirm this one.
    if (!grant || !subjects.includes(grant.subject)) return refuse("apple_confirmation_failed");
  }

  if (await dependencies.deleteUser(userId) === "ownerMustTransfer") {
    return refuse("owner_must_transfer");
  }

  if (grant) await revokeWithRetries(grant.refreshToken, dependencies);
  return Response.json({ deleted: true });
}

/** The account is already gone, so a failure is logged instead of reported as an error. */
async function revokeWithRetries(token: string, dependencies: Dependencies): Promise<void> {
  for (let attempt = 1; attempt <= REVOKE_ATTEMPTS; attempt++) {
    try {
      return await dependencies.revokeApple(token);
    } catch {
      dependencies.log(`Apple revocation attempt ${attempt} of ${REVOKE_ATTEMPTS} failed`);
    }
  }
}
