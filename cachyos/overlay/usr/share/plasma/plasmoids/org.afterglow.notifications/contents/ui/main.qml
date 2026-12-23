/*
 * Halflight Notifications: new ones appear as cards above the clock, the bell on the taskbar
 * opens the earlier ones. It takes the place of KDE's notifications in the tray and follows the
 * same settings (System Settings > Notifications, Do Not Disturb, and each app's own).
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NM
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    readonly property int cardWidth: Kirigami.Units.gridUnit * 20
    property date now: new Date()
    property var replyTo: null           // the notification being answered in the list
    readonly property int unread: earlier.unreadNotificationsCount

    Plasmoid.icon: quiet ? "notifications-disabled" : "notifications"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: i18n("Notifications")
    toolTipSubText: quiet ? i18n("Do Not Disturb is on") : unread > 0 ? i18np("%1 new", "%1 new", unread) : i18n("Nothing new")

    // ---------------------------------------------------------------- Do Not Disturb
    NM.Settings { id: settings }
    readonly property bool quiet: {
        const until = settings.notificationsInhibitedUntil;
        return (!!until && !isNaN(until.getTime()) && now.getTime() < until.getTime())
            || settings.notificationsInhibitedByApplication
            || (settings.inhibitNotificationsWhenFullscreen && settings.fullscreenFocused)
            || (settings.inhibitNotificationsWhenScreensMirrored && settings.screensMirrored);
    }
    onQuietChanged: {
        NM.Server.inhibited = quiet;
        if (!quiet)
            fresh.showInhibitionSummary(settings.lowPriorityHistory ? NM.Notifications.LowUrgency : NM.Notifications.NormalUrgency,
                                        settings.historyBlacklistedApplications, settings.historyBlacklistedServices);
    }
    Component.onCompleted: NM.Server.inhibited = quiet
    function setQuiet(on) {
        if (on) {
            const d = new Date();
            d.setFullYear(d.getFullYear() + 1);         // until switched off
            settings.notificationsInhibitedUntil = d;
        } else {
            settings.notificationsInhibitedUntil = undefined;
            settings.revokeApplicationInhibitions();
            settings.fullscreenFocused = false;
            settings.screensMirrored = false;
        }
        settings.save();
        now = new Date();
    }
    Connections {
        target: settings
        function onNotificationsInhibitedUntilChanged() { root.now = new Date(); }
    }
    Timer { interval: 20000; repeat: true; running: true; onTriggered: root.now = new Date() }

    // ---------------------------------------------------------------- what the cards need
    function ago(note) {
        const t = note.updated && !isNaN(note.updated) ? note.updated : note.created;
        if (!t || isNaN(t) || (note.type === NM.Notifications.JobType && note.jobState !== NM.Notifications.JobStateStopped)) return "";
        const minutes = Math.floor((now.getTime() - t.getTime()) / 60000);
        if (minutes < 1) return i18n("now");
        if (minutes < 60) return i18np("%1 min ago", "%1 min ago", minutes);
        if (t.toDateString() === now.toDateString()) return Qt.formatTime(t, Locale.ShortFormat);
        return Qt.formatDate(t, Locale.ShortFormat);
    }
    function target(note) {
        const url = note.jobDetails ? String(note.jobDetails.effectiveDestUrl || "") : "";
        return url;
    }
    TaskManager.TasksModel { id: windows; groupMode: TaskManager.TasksModel.GroupDisabled }
    // Clicking a card: what the app wants, or the picture, or the app's window.
    function open(card) {
        const note = card.note;
        if (note.hasDefaultAction) { card.rows.invokeDefaultAction(card.at, card.behaviour); return; }
        if (card.picture) Qt.openUrlExternally(card.picture);
        else for (let i = 0; i < windows.count; i++) {
            const at = windows.index(i, 0);
            if (windows.data(at, TaskManager.AbstractTasksModel.AppId) === note.desktopEntry
                    || windows.data(at, TaskManager.AbstractTasksModel.AppId) === note.desktopEntry + ".desktop") {
                windows.requestActivate(at);
                break;
            }
        }
        if (!note.resident) card.rows.close(card.at);
    }

    // ---------------------------------------------------------------- new ones: the cards
    NM.Notifications {
        id: fresh
        limit: 5
        showExpired: false
        showDismissed: false
        showAddedDuringInhibition: false
        blacklistedDesktopEntries: settings.popupBlacklistedApplications
        blacklistedNotifyRcNames: settings.popupBlacklistedServices
        whitelistedDesktopEntries: root.quiet ? settings.doNotDisturbPopupWhitelistedApplications : []
        whitelistedNotifyRcNames: root.quiet ? settings.doNotDisturbPopupWhitelistedServices : []
        showJobs: settings.jobsInNotifications
        sortMode: NM.Notifications.SortByDate
        sortOrder: Qt.AscendingOrder                    // the newest is nearest the clock
        groupMode: NM.Notifications.GroupDisabled
        urgencies: (!root.quiet || settings.criticalPopupsInDoNotDisturbMode ? NM.Notifications.CriticalUrgency : 0)
                   | (!root.quiet ? NM.Notifications.NormalUrgency : 0)
                   | (!root.quiet && settings.lowPriorityPopups ? NM.Notifications.LowUrgency : 0)
        onShowNotificationsRequested: root.expanded = true
    }

    PlasmaCore.Dialog {
        id: stack
        type: PlasmaCore.Dialog.Notification
        location: PlasmaCore.Types.Floating
        flags: Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        backgroundHints: PlasmaCore.Dialog.NoBackground
        hideOnWindowDeactivate: false
        visible: cards.count > 0 && !root.expanded

        readonly property rect screen: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        readonly property rect avail: Plasmoid.containment ? Plasmoid.containment.availableScreenRect : Qt.rect(0, 0, 0, 0)
        readonly property int edge: 12
        // Where System Settings puts them; next to the clock unless someone chose otherwise.
        readonly property int where: settings.popupPosition
        readonly property bool atTop: where === NM.Settings.TopLeft || where === NM.Settings.TopCenter || where === NM.Settings.TopRight
        readonly property bool atLeft: where === NM.Settings.TopLeft || where === NM.Settings.BottomLeft
        readonly property bool inMiddle: where === NM.Settings.TopCenter || where === NM.Settings.BottomCenter
        x: screen.x + avail.x + (atLeft ? edge : inMiddle ? Math.round((avail.width - width) / 2) : avail.width - width - edge)
        y: screen.y + avail.y + (atTop ? edge : avail.height - height - edge)

        mainItem: Item {
            width: root.cardWidth
            height: Math.max(1, column.height)
            Column {
                id: column
                width: parent.width
                spacing: 10
                move: Transition { NumberAnimation { properties: "y"; duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
                Repeater {
                    id: cards
                    model: fresh
                    delegate: Card {
                        id: card
                        required property var model
                        required property int index
                        note: model
                        row: index
                        rows: fresh
                        applet: root
                        width: root.cardWidth
                        height: implicitHeight

                        opacity: 0
                        transform: Translate { id: slide; x: 28 }
                        ParallelAnimation {
                            id: arrive
                            NumberAnimation { target: card; property: "opacity"; to: 1; duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic }
                            NumberAnimation { target: slide; property: "x"; to: 0; duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic }
                        }
                        readonly property string ident: String(model.notificationId)
                        Component.onCompleted: {
                            fresh.stopTimeout(at);          // the timer below decides
                            fresh.playSoundHint(at);
                            if (!job && model.desktopEntry && !model.notifyRcName) {
                                // So the app can be found in System Settings later
                                settings.registerKnownApplication(model.desktopEntry);
                                settings.save();
                            }
                            arrive.start();
                        }
                        onHoveredChanged: if (hovered) model.read = true
                        onReplyWanted: { root.replyTo = ident; root.expanded = true; }

                        readonly property int stay: {
                            const usual = settings.popupTimeout + (picture ? 5000 : 0);
                            if (job && running) return settings.permanentJobPopups ? 0 : usual;
                            return model.timeout === -1 ? usual : model.timeout;
                        }
                        Timer {
                            id: leave
                            interval: Math.max(1, card.stay)
                            running: card.stay > 0 && !card.hovered && stack.visible
                            onTriggered: {
                                const usable = card.model.hasDefaultAction || card.asks || !!card.model.configureActionLabel;
                                if (card.job && card.running) card.model.dismissed = true;
                                else if (card.model.resident || (usable && !card.model.transient)) card.model.expired = true;
                                else fresh.expire(card.at);
                            }
                        }
                        // An update to the same notification starts its time again.
                        readonly property var changed: model.updated
                        onChangedChanged: if (leave.running) leave.restart()
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- the bell
    compactRepresentation: MouseArea {
        id: bell
        Layout.minimumWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.largeSpacing * 2
        Layout.maximumWidth: Layout.minimumWidth
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        property bool wasOpen: false
        Accessible.name: root.toolTipMainText
        Accessible.description: root.toolTipSubText
        Accessible.role: Accessible.Button
        onPressed: wasOpen = root.expanded
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) root.setQuiet(!root.quiet);
            else root.expanded = !wasOpen;
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: implicitWidth
            width: implicitWidth
            height: width
            source: Plasmoid.icon
            active: bell.containsMouse
            Rectangle {
                visible: root.unread > 0 && !root.quiet
                anchors { right: parent.right; top: parent.top; rightMargin: -3; topMargin: -3 }
                width: 9
                height: 9
                radius: 4.5
                color: "#f0a35e"
                border.width: 1.5
                border.color: "#1c2229"
            }
        }
    }

    // ---------------------------------------------------------------- earlier ones: the list
    NM.Notifications {
        id: earlier
        showExpired: true
        showDismissed: true
        showJobs: settings.jobsInNotifications
        sortMode: NM.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
        groupMode: NM.Notifications.GroupDisabled
        blacklistedDesktopEntries: settings.historyBlacklistedApplications
        blacklistedNotifyRcNames: settings.historyBlacklistedServices
        urgencies: NM.Notifications.CriticalUrgency | NM.Notifications.NormalUrgency
                   | (settings.lowPriorityHistory ? NM.Notifications.LowUrgency : 0)
    }
    onExpandedChanged: {
        now = new Date();
        if (root.expanded) fresh.hideInhibitionSummary();
        else {
            earlier.lastRead = undefined;               // everything so far has been seen
            replyTo = null;
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: root.cardWidth + Kirigami.Units.largeSpacing * 2
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth
        Layout.minimumHeight: Kirigami.Units.gridUnit * 14
        Layout.preferredHeight: Math.min(Kirigami.Units.gridUnit * 34, heading.implicitHeight + (list.count ? list.contentHeight : Kirigami.Units.gridUnit * 10) + Kirigami.Units.gridUnit * 2)
        Layout.maximumHeight: Kirigami.Units.gridUnit * 34
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            id: heading
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            Layout.bottomMargin: 0
            Kirigami.Heading { Layout.fillWidth: true; level: 3; text: i18n("Notifications") }
            PC3.ToolButton {
                icon.name: "notifications-disabled"
                text: i18n("Do Not Disturb")
                checkable: true
                checked: root.quiet
                onClicked: { root.setQuiet(checked); checked = Qt.binding(() => root.quiet); }
            }
            PC3.ToolButton {
                visible: list.count > 0
                text: i18n("Clear all")
                onClicked: earlier.clear(NM.Notifications.ClearExpired)
            }
        }
        PC3.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            PC3.ScrollBar.horizontal.policy: PC3.ScrollBar.AlwaysOff
            ListView {
                id: list
                model: earlier
                spacing: 10
                clip: true
                leftMargin: Kirigami.Units.largeSpacing
                rightMargin: Kirigami.Units.largeSpacing
                bottomMargin: Kirigami.Units.largeSpacing
                delegate: Card {
                    required property var model
                    required property int index
                    note: model
                    row: index
                    rows: earlier
                    applet: root
                    listed: true
                    width: root.cardWidth
                    height: implicitHeight
                    replying: !!model.hasReplyAction && root.replyTo === String(model.notificationId)
                    onReplyWanted: root.replyTo = String(model.notificationId)
                }
                PC3.Label {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: NM.Server.valid ? i18n("Nothing here. New notifications show up above the clock.")
                                          : i18n("Another program is showing notifications.")
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    color: "#a0abb7"
                }
            }
        }
    }
}
