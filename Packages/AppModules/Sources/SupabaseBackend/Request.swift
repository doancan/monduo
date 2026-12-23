import Core
import Supabase

/// Runs a data request on behalf of the signed-in user and maps every failure to the domain.
///
/// The session is checked (and refreshed when expired) first: without it the SDK would fall back
/// to the anon key and the database would answer "permission denied" instead of "signed out".
func authorizedRequest<T>(
    _ client: SupabaseClient, _ operation: () async throws -> T
) async throws(RepositoryError) -> T {
    do {
        _ = try await client.auth.session
        do {
            return try await operation()
        } catch let error as PostgrestError
            where ErrorMapping.repositoryError(from: error) == .notAuthenticated
        {
            // The server rejected a token that still looks valid here, e.g. because the phone's
            // clock is behind. Nothing was carried out, so a new token may try once more.
            try await client.auth.refreshSession()
            return try await operation()
        }
    } catch {
        throw ErrorMapping.repositoryError(from: error)
    }
}
