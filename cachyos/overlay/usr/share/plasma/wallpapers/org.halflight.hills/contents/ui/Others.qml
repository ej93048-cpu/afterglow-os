// The other people on this PC, for the lock screen. Choosing one opens the sign-in screen.
import QtQuick
import org.kde.plasma.private.sessions
import org.kde.plasma.workspace.dbus as DBus

QtObject {
    id: others
    property var found: []
    readonly property SessionManagement session: SessionManagement {}
    function change() { session.switchUser(); }

    function ask(path, iface, member, args, then) {
        DBus.SystemBus.asyncCall({ service: "org.freedesktop.Accounts", path: path, iface: iface, member: member, arguments: args },
                                 reply => then(reply.value), () => {});
    }
    Component.onCompleted: {
        if (!session.canSwitchUser) return;
        ask("/org/freedesktop/Accounts", "org.freedesktop.Accounts", "ListCachedUsers", [], paths => {
            for (const path of paths) {
                ask(String(path), "org.freedesktop.DBus.Properties", "GetAll", [new DBus.string("org.freedesktop.Accounts.User")], user => {
                    if (user.UserName === kscreenlocker_userName || user.SystemAccount) return;
                    // kscreenlocker_userName is the full name where there is one.
                    if (user.RealName && user.RealName === kscreenlocker_userName) return;
                    others.found = others.found.concat([{ name: String(user.UserName), realName: String(user.RealName || ""),
                                                          icon: user.IconFile ? "file://" + user.IconFile : "" }]);
                });
            }
        });
    }
}
