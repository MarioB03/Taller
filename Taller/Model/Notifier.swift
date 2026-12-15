import AppKit
import Foundation
import TallerCore
import UserNotifications

/// Avisos del sistema cuando una sesión espera o termina. El permiso se pide la primera
/// vez que haría falta notificar. Al pulsar un aviso se activa la app y se abre esa sesión.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let enabledKey = "notificationsEnabled"
    private static let sessionKey = "sessionID"
    private static let permissionKey = "permissionID"
    /// Avisos de permiso: llevan los botones Permitir y Denegar.
    private static let permissionCategory = "permiso"
    private static let allowAction = "permitir"
    private static let denyAction = "denegar"

    /// Se llama al pulsar un aviso para seleccionar la sesión.
    var onOpenSession: ((UUID) -> Void)?
    /// Ids de avisos de permiso ya retirados (crece poco: uno por permiso respondido).
    private var withdrawn: Set<String> = []
    /// Se llama al pulsar Permitir o Denegar en un aviso de permiso: sesión y petición.
    var onAnswerPermission: ((PermissionAnswer, UUID, UUID) -> Void)?

    override init() {
        super.init()
        // Pronto, para que los clics funcionen también al relanzar la app desde un aviso.
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        // Sin `.foreground`: responder no trae la ventana delante.
        let allow = UNNotificationAction(identifier: Self.allowAction, title: "Permitir", options: [])
        let deny = UNNotificationAction(identifier: Self.denyAction, title: "Denegar", options: [.destructive])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.permissionCategory, actions: [allow, deny], intentIdentifiers: []),
        ])
    }

    /// Quita el aviso de un permiso que ya no está pendiente.
    func withdrawPermission(_ requestID: UUID) {
        // Si su aviso aún se está publicando (va en un Task), se quita al terminar.
        withdrawn.insert(requestID.uuidString)
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [requestID.uuidString])
        center.removePendingNotificationRequests(withIdentifiers: [requestID.uuidString])
    }

    /// Identificador del aviso de espera o de fin de la sesión (no el de un permiso).
    private static func noticeID(_ sessionID: UUID) -> String { "\(sessionID.uuidString)-aviso" }

    /// Quita el aviso de espera o de fin de la sesión: al abrirla o cerrarla ya no dice nada.
    func withdrawNotice(for sessionID: UUID) {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.noticeID(sessionID)])
        center.removePendingNotificationRequests(withIdentifiers: [Self.noticeID(sessionID)])
    }

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    func notifyIfNeeded(
        session: SessionModel,
        old: SessionStatus,
        new: SessionStatus,
        appIsActive: Bool,
        isVisible: Bool,
        holdFinish: Bool = false
    ) {
        guard let kind = NotificationRule.shouldNotify(
            old: old, new: new, appIsActive: appIsActive, isVisible: isVisible, enabled: Self.isEnabled,
            holdFinish: holdFinish
        ) else { return }
        notify(kind, session: session)
    }

    /// El "Ha terminado" retenido mientras había subagentes en marcha (`SubagentGate`).
    func notifyDeferredFinish(session: SessionModel, appIsActive: Bool, isVisible: Bool) {
        guard let kind = NotificationRule.deferredFinish(
            appIsActive: appIsActive, isVisible: isVisible, enabled: Self.isEnabled
        ) else { return }
        notify(kind, session: session)
    }

    private func notify(_ kind: NotificationKind, session: SessionModel) {
        let content = UNMutableNotificationContent()
        content.title = session.displayName
        // Uno por sesión: el aviso nuevo sustituye al anterior en el Centro de notificaciones en
        // vez de acumularse uno por turno.
        var identifier = Self.noticeID(session.id)
        content.userInfo = [Self.sessionKey: session.id.uuidString]
        switch kind {
        case .waiting(let message):
            content.body = message
            if let permission = session.pendingPermission {
                // Con el id de la petición: así se retira al contestarla y sus botones no
                // responden a otra que llegue después.
                identifier = permission.id.uuidString
                content.body = "Pide permiso: \(permission.summary)"
                content.categoryIdentifier = Self.permissionCategory
                content.userInfo[Self.permissionKey] = permission.id.uuidString
            }
        case .finished:
            content.body = "Ha terminado"
        }
        content.sound = .default
        post(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    /// Otra sesión (`otherName`) ha editado `path`, que `session` también tiene. Uno por sesión y
    /// fichero; quien decide que es la primera vez es `FileClaims`. Al pulsarlo se abre la sesión.
    func notifyClash(session: SessionModel, path: String, otherName: String) {
        guard Self.isEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = session.displayName
        content.body = "\((path as NSString).lastPathComponent) también lo editó \(otherName)"
        content.userInfo = [Self.sessionKey: session.id.uuidString]
        content.sound = .default
        post(UNNotificationRequest(identifier: "\(session.id.uuidString)-choque-\(path)", content: content,
                                   trigger: nil))
    }

    /// Pide la autorización la primera vez y publica el aviso.
    private func post(_ request: UNNotificationRequest) {
        Task {
            let center = UNUserNotificationCenter.current()
            do {
                let settings = await center.notificationSettings()
                if settings.authorizationStatus == .notDetermined {
                    guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
                } else if settings.authorizationStatus == .denied {
                    return
                }
                try await center.add(request)
                // El permiso se contestó mientras se publicaba: no se deja un aviso huérfano.
                if withdrawn.contains(request.identifier) {
                    center.removeDeliveredNotifications(withIdentifiers: [request.identifier])
                }
            } catch {
                AppLog.error("No se pudo enviar la notificación: \(error.localizedDescription)", category: "Notifier")
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // La app puede estar activa con la sesión no visible: se muestra igualmente.
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let raw = info["sessionID"] as? String
        guard let raw, let id = UUID(uuidString: raw) else { return }
        let answer: PermissionAnswer? = switch response.actionIdentifier {
        case "permitir": .allow
        case "denegar": .deny
        default: nil
        }
        if let answer {
            guard let rawRequest = info["permissionID"] as? String,
                  let requestID = UUID(uuidString: rawRequest) else { return }
            await MainActor.run { self.onAnswerPermission?(answer, id, requestID) }
            return
        }
        await MainActor.run {
            NSApp.activate()
            self.onOpenSession?(id)
        }
    }
}
