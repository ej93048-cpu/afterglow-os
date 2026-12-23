/*
 * One notification, above the taskbar or in the list. The coloured edge says what kind it is:
 * amber when an app wants an answer, blue when it only tells you something, red when it's urgent.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.notificationmanager as NM

Item {
    id: card

    required property var note          // a row of the notifications model
    required property int row
    required property NM.Notifications rows
    required property var applet        // main.qml
    property bool listed: false         // in the list rather than above the taskbar
    property bool replying: false

    readonly property var at: rows.index(row, 0)
    readonly property bool job: note.type === NM.Notifications.JobType
    readonly property bool running: job && note.jobState !== NM.Notifications.JobStateStopped
    readonly property bool urgent: note.urgency === NM.Notifications.CriticalUrgency || (job && !!note.jobError)
    readonly property bool asks: !job && (note.hasReplyAction || (note.actionNames || []).length > 0)
    readonly property bool usable: !note.expired || !!note.resident || !listed
    readonly property bool hovered: hover.hovered
    readonly property int pad: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
    readonly property int behaviour: note.resident ? NM.Notifications.None : NM.Notifications.Close
    // The server wraps the text in <html>, which one-paragraph text doesn't need.
    readonly property string body: String(note.body || "").replace(/^<\?xml[^>]*\?>/, "").replace(/<\/?html>/g, "")
    readonly property string picture: {
        for (const u of note.urls || [])
            if (/\.(png|jpe?g|webp|gif|bmp)$/i.test(String(u)) && String(u).startsWith("file:")) return String(u);
        return "";
    }
    readonly property string title: {
        if (!job) return note.summary || note.applicationName || "";
        if (note.jobState === NM.Notifications.JobStateSuspended) return i18n("%1 (paused)", note.summary);
        if (running) return note.summary || "";
        return note.jobError ? i18n("%1 failed", note.summary) : i18n("%1 finished", note.summary);
    }

    signal replyWanted()

    implicitHeight: column.implicitHeight + 2 * pad
    Accessible.role: Accessible.Notification
    Accessible.name: title
    Accessible.description: note.accessibleDescription || ""

    HoverHandler { id: hover }

    // The edge: a rounded shape in its colour, covered by the card from 4 px on.
    Rectangle {
        anchors.fill: parent
        radius: 12
        gradient: Gradient {
            GradientStop { position: 0; color: card.urgent ? "#f0a0a0" : card.asks ? "#ffd59a" : "#9ccbe8" }
            GradientStop { position: 1; color: card.urgent ? "#d06060" : card.asks ? "#e9824a" : "#3f7ba3" }
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 4
        radius: 12
        topLeftRadius: 9
        bottomLeftRadius: 9
        color: hover.hovered && press.enabled ? "#242c35" : "#1f262e"
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }
    Rectangle {
        anchors.fill: parent
        radius: 12
        color: "transparent"
        border.width: 1
        border.color: "#1fffffff"
    }

    TapHandler {
        id: press
        enabled: card.usable && !card.job && (!!card.note.hasDefaultAction || !!card.note.desktopEntry || card.picture !== "")
        onTapped: card.applet.open(card)
    }
    TapHandler {
        acceptedButtons: Qt.MiddleButton
        enabled: !!card.note.closable
        onTapped: card.rows.close(card.at)
    }

    component CardButton: Rectangle {
        id: button
        property string text
        property bool main: false
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: Kirigami.Units.gridUnit * 1.9
        radius: 7
        color: main ? (over.hovered ? "#45799f" : "#3a6d94") : Qt.rgba(1, 1, 1, over.hovered ? 0.14 : 0.08)
        activeFocusOnTab: true
        border.width: activeFocus ? 2 : 0
        border.color: "#9ccbe8"
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        PC3.Label {
            anchors.fill: parent
            anchors.margins: 6
            text: button.text
            textFormat: Text.PlainText
            color: button.main ? "#ffffff" : "#e6eaee"
            font.weight: Font.Medium
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: button.clicked() }
    }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: card.pad; leftMargin: card.pad + 4 }
        spacing: Kirigami.Units.smallSpacing

        // Which app, when, and close
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing * 2
            Kirigami.Icon {
                implicitWidth: Kirigami.Units.iconSizes.small + 2
                implicitHeight: implicitWidth
                source: card.note.applicationIconName || "notifications"
            }
            PC3.Label {
                Layout.fillWidth: true
                text: {
                    const from = [card.note.applicationName, card.note.originName].filter(s => !!s).join(", ");
                    return [from, card.applet.ago(card.note)].filter(s => !!s).join(", ");
                }
                textFormat: Text.PlainText
                font: Kirigami.Theme.smallFont
                color: "#a0abb7"
                elide: Text.ElideRight
            }
            PC3.ToolButton {
                visible: !!card.note.configurable && hover.hovered
                implicitWidth: Kirigami.Units.gridUnit * 1.3
                implicitHeight: implicitWidth
                icon.name: "configure"
                icon.width: Kirigami.Units.iconSizes.small
                display: PC3.AbstractButton.IconOnly
                text: card.note.configureActionLabel || i18n("Choose what this app may show")
                PC3.ToolTip.text: text
                PC3.ToolTip.visible: hovered
                onClicked: card.rows.configure(card.at)
            }
            PC3.ToolButton {
                visible: !!card.note.closable || (card.running && !card.listed)
                implicitWidth: Kirigami.Units.gridUnit * 1.3
                implicitHeight: implicitWidth
                icon.name: "window-close"
                icon.width: Kirigami.Units.iconSizes.small
                display: PC3.AbstractButton.IconOnly
                text: card.running ? i18n("Hide (it carries on)") : i18n("Close")
                PC3.ToolTip.text: text
                PC3.ToolTip.visible: hovered
                onClicked: card.running ? card.note.dismissed = true : card.rows.close(card.at)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                spacing: 2
                PC3.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: card.title
                    textFormat: Text.PlainText
                    color: "#ffffff"
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                PC3.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: card.job && card.running ? "" : card.body
                    textFormat: Text.StyledText
                    linkColor: "#9ccbe8"
                    color: "#c5ced6"
                    wrapMode: Text.Wrap
                    maximumLineCount: card.listed ? 12 : 5
                    elide: Text.ElideRight
                    onLinkActivated: link => Qt.openUrlExternally(link)
                }
            }
            Kirigami.Icon {
                Layout.alignment: Qt.AlignTop
                visible: valid && !card.picture && !card.job
                         && (!!card.note.image || (!!card.note.iconName && card.note.iconName !== card.note.applicationIconName))
                implicitWidth: Kirigami.Units.iconSizes.large
                implicitHeight: implicitWidth
                source: card.note.image || card.note.iconName || ""
            }
        }

        // A screenshot or picture it is about
        Image {
            Layout.fillWidth: true
            Layout.preferredHeight: status === Image.Ready ? Math.min(width * implicitHeight / implicitWidth, Kirigami.Units.gridUnit * 8) : 0
            Layout.topMargin: visible ? Kirigami.Units.smallSpacing : 0
            visible: card.picture !== "" && status === Image.Ready
            source: card.picture
            sourceSize.width: 640
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
        }

        // Copying, downloading and the like
        ColumnLayout {
            Layout.fillWidth: true
            visible: card.running
            spacing: Kirigami.Units.smallSpacing
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                implicitHeight: 5
                radius: 2.5
                color: "#22ffffff"
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(100, card.note.percentage || 0)) / 100
                    height: parent.height
                    radius: 2.5
                    color: "#7fb2d9"
                    Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration } }
                }
            }
            PC3.Label {
                text: i18n("%1%", card.note.percentage || 0)
                font: Kirigami.Theme.smallFont
                color: "#a0abb7"
            }
        }

        // What you can do with it
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing * 2
            visible: !card.replying && card.usable && choices.count > 0
            Repeater {
                id: choices
                model: {
                    const out = [];
                    if (card.job) {
                        const paused = card.note.jobState === NM.Notifications.JobStateSuspended;
                        if (card.running && card.note.suspendable) out.push({ id: paused ? "job-resume" : "job-pause", label: paused ? i18n("Resume") : i18n("Pause") });
                        if (card.running && card.note.killable) out.push({ id: "job-cancel", label: i18n("Cancel") });
                        if (!card.running && !card.note.jobError && card.applet.target(card.note)) out.push({ id: "job-open", label: i18n("Open") });
                        return out;
                    }
                    if (card.note.hasReplyAction) out.push({ id: "reply", label: card.note.replyActionLabel || i18n("Reply") });
                    const ids = card.note.actionNames || [], labels = card.note.actionLabels || [];
                    for (let i = 0; i < ids.length && out.length < 3; i++) out.push({ id: ids[i], label: labels[i] || ids[i] });
                    return out;
                }
                CardButton {
                    required property var modelData
                    required property int index
                    text: modelData.label
                    main: index === 0 && !card.running
                    onClicked: {
                        switch (modelData.id) {
                        case "job-resume": card.rows.resumeJob(card.at); break;
                        case "job-pause": card.rows.suspendJob(card.at); break;
                        case "job-cancel": card.rows.killJob(card.at); break;
                        case "job-open": Qt.openUrlExternally(card.applet.target(card.note)); card.rows.close(card.at); break;
                        case "reply": card.replyWanted(); break;
                        default: card.rows.invokeAction(card.at, modelData.id, card.behaviour);
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            visible: card.replying
            onVisibleChanged: if (visible) answer.forceActiveFocus()
            Component.onCompleted: if (visible) answer.forceActiveFocus()
            PC3.TextField {
                id: answer
                Layout.fillWidth: true
                placeholderText: card.note.replyPlaceholderText || i18n("Type a reply")
                onAccepted: if (text !== "") card.rows.reply(card.at, text, card.behaviour)
            }
            PC3.Button {
                text: card.note.replySubmitButtonText || i18n("Send")
                enabled: answer.text !== ""
                onClicked: answer.accepted()
            }
        }
    }
}
