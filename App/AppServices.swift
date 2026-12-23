import Core
import SupabaseBackend

/// The port implementations the app runs with. The only place that knows which backend is used.
nonisolated struct AppServices: Sendable {
    let auth: any AuthService
    let households: any HouseholdRepository
    let householdData: any HouseholdDataRepository
    let cache: any HouseholdCache
    let backups: any BackupStorage

    static func live(_ configuration: AppConfiguration) -> AppServices {
        let supabase = SupabaseServices(
            configuration: configuration.backend, sessionStorage: .keychain)
        return AppServices(
            auth: supabase.auth, households: supabase.households,
            householdData: supabase.householdData, cache: HouseholdFileCache(),
            backups: ICloudBackupStorage())
    }
}
