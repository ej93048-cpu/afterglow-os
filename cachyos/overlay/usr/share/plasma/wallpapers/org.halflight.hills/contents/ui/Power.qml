// Restart and shut down for the lock screen, where apps may still have unsaved work.
import QtQuick
import org.kde.plasma.private.sessions

QtObject {
    readonly property SessionManagement session: SessionManagement {}
    readonly property string warning: "Unsaved work will be lost."
    readonly property string cancel: "Cancel"
    readonly property var actions: [
        { icon: "system-reboot", text: "Restart", asks: true, can: session.canReboot, run: () => session.requestReboot(SessionManagement.ConfirmationMode.Skip) },
        { icon: "system-shutdown", text: "Shut Down", asks: true, can: session.canShutdown, run: () => session.requestShutdown(SessionManagement.ConfirmationMode.Skip) }
    ].filter(a => a.can)
}
