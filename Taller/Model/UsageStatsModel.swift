import Foundation
import Observation
import TallerCore

/// Datos de la ventana de Estadísticas: todos los transcripts de Claude Code, leídos fuera del
/// hilo principal y sin solapes. Lo leído se guarda en una caché en Application Support
/// (`UsageStatsScanner.cacheFileName`): al arrancar se cargan de ahí las cifras y luego solo se
/// lee lo añadido desde la última vez. Sin caché, la primera lectura recorre todo y puede tardar
/// unos segundos. Solo lectura de `~/.claude/projects` y sin red.
@Observable @MainActor
final class UsageStatsModel {
    var period: StatsPeriod = .month {
        didSet { if period != oldValue { recompute() } }
    }
    /// `nil` hasta tener datos (de la caché o de la primera lectura).
    private(set) var report: UsageReport?
    private(set) var isScanning = false
    /// Fin de la última lectura de los transcripts; `nil` mientras solo hay lo de la caché.
    private(set) var updatedAt: Date?

    static let refreshInterval: Duration = .seconds(60)

    /// `nil` desactiva la caché (p. ej. si no se pudo crear Application Support).
    @ObservationIgnored private let cacheURL: URL?
    @ObservationIgnored private var scanner = UsageStatsScanner()
    @ObservationIgnored private var hasData = false
    @ObservationIgnored private var cacheChecked = false
    @ObservationIgnored private var inFlight = false
    @ObservationIgnored private var pending = false
    @ObservationIgnored private var computeGeneration = 0
    /// Sube cada vez que cambian los datos: con ella se sabe si `activity` sigue valiendo.
    @ObservationIgnored private var dataVersion = 0
    /// Heatmap y horas de la última versión de los datos y del día en que se calcularon.
    @ObservationIgnored private var activity: (version: Int, day: Date, value: UsageReport.Activity)?
    /// Última vez que se escribió la caché en disco (son varios MB): como mucho cada `cacheSaveInterval`.
    @ObservationIgnored private var lastCacheSave: Date?
    @ObservationIgnored private var unsavedCache = false
    static let cacheSaveInterval: TimeInterval = 5 * 60

    init(cacheURL: URL?) {
        self.cacheURL = cacheURL
    }

    func refresh() {
        guard !inFlight else {
            pending = true
            return
        }
        inFlight = true
        isScanning = true
        Task {
            if !cacheChecked {
                cacheChecked = true
                await loadCache()
            }
            let current = scanner
            let cacheURL = cacheURL
            let dueToSave = lastCacheSave.map { Date().timeIntervalSince($0) >= Self.cacheSaveInterval } ?? true
            let carried = unsavedCache
            let (updated, changed, saved) = await Task.detached(priority: .utility) {
                var s = current
                let changed = s.update()
                var saved = false
                if changed || carried, dueToSave, let cacheURL {
                    do {
                        try s.saveCache(to: cacheURL)
                        saved = true
                    } catch {
                        AppLog.error("No se pudo guardar la caché de estadísticas: \(error.localizedDescription)",
                                     category: "Estadísticas")
                    }
                }
                return (s, changed, saved)
            }.value
            scanner = updated
            if changed { dataVersion += 1 }
            if saved {
                lastCacheSave = Date()
                unsavedCache = false
            } else if changed {
                unsavedCache = true
            }
            hasData = true
            updatedAt = Date()
            recompute()
            inFlight = false
            isScanning = false
            if pending {
                pending = false
                refresh()
            }
        }
    }

    /// Carga la caché y enseña ya sus cifras, mientras se lee lo nuevo.
    private func loadCache() async {
        guard let cacheURL else { return }
        let loaded = await Task.detached(priority: .userInitiated) {
            UsageStatsScanner(cacheAt: cacheURL)
        }.value
        guard let loaded else { return }
        scanner = loaded
        dataVersion += 1
        hasData = true
        recompute()
    }

    /// Recalcula el informe del periodo elegido, también fuera del hilo principal. Si mientras
    /// tanto se pide otro, gana el último.
    private func recompute() {
        guard hasData else { return }
        computeGeneration += 1
        let generation = computeGeneration
        let data = scanner.data
        let period = period
        let version = dataVersion
        let today = Calendar.current.startOfDay(for: Date())
        let cached = activity.flatMap { $0.version == version && $0.day == today ? $0.value : nil }
        Task {
            let (result, computed) = await Task.detached(priority: .userInitiated) {
                let activity = cached ?? UsageReport.Activity(data: data)
                return (UsageReport(data: data, period: period, activity: activity), activity)
            }.value
            if cached == nil, version == dataVersion { activity = (version, today, computed) }
            guard generation == computeGeneration else { return }
            if report != result { report = result }
        }
    }
}
