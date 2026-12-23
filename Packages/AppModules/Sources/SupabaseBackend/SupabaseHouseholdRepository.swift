import Core
import Foundation
import Supabase

struct SupabaseHouseholdRepository: HouseholdRepository {
    private struct CreateParams: Encodable {
        let householdName: String
        enum CodingKeys: String, CodingKey { case householdName = "household_name" }
    }

    let client: SupabaseClient

    func currentHousehold() async throws(RepositoryError) -> Household? {
        let rows: [HouseholdRow] = try await authorizedRequest(client) {
            try await client.from("households")
                .select("id,name")
                .order("created_at")
                .limit(1)
                .execute()
                .value
        }
        return try rows.first?.domain()
    }

    func createHousehold(named name: HouseholdName) async throws(RepositoryError) -> Household {
        let params = CreateParams(householdName: name.value)
        let row: HouseholdRow = try await authorizedRequest(client) {
            try await client.rpc("create_household", params: params).execute().value
        }
        return try row.domain()
    }

    func setMemberName(_ name: MemberName) async throws(RepositoryError) {
        try await authorizedRequest(client) {
            let user = try await client.auth.session.user.id
            try await client.from("household_members")
                .update(["display_name": name.value], returning: .minimal)
                .eq("user_id", value: user).execute()
        }
    }

    func join(code: String, memberName: MemberName?) async throws(RepositoryError) -> Bool {
        try await authorizedRequest(client) {
            let home: UUID? = try await client.rpc(
                "accept_invite",
                params: ["invite_code": code, "member_name": memberName?.value ?? ""]
            ).execute().value
            return home != nil
        }
    }

    func createInvite() async throws(RepositoryError) -> HouseholdInvite {
        struct Row: Decodable {
            let code: String
            let expires_at: Date
        }
        let rows: [Row] = try await authorizedRequest(client) {
            try await client.rpc("create_invite").execute().value
        }
        guard let row = rows.first else { throw .unexpected }
        return HouseholdInvite(code: row.code, expiresAt: row.expires_at)
    }

    func leave() async throws(RepositoryError) {
        _ = try await authorizedRequest(client) {
            try await client.rpc("leave_household").execute()
        }
    }

    func removeMember(_ member: UserID) async throws(RepositoryError) {
        _ = try await authorizedRequest(client) {
            try await client.rpc("remove_member", params: ["target": member.rawValue]).execute()
        }
    }

    func setRole(_ role: HouseholdRole, of member: UserID) async throws(RepositoryError) {
        _ = try await authorizedRequest(client) {
            try await client.rpc(
                "set_member_role",
                params: ["target": member.rawValue.uuidString, "new_role": role.rawValue]
            ).execute()
        }
    }
}
