import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Afterglow Settings: the Ember Rail layout shared with Afterglow Files. A dark rail on
// the left (search, then every section), the page on the right. KDE modules we don't
// draw ourselves are listed under the rail's lower sections and open in their own window.
Kirigami.ApplicationWindow {
    id: win
    title: "Settings"
    width: Kirigami.Units.gridUnit * 62
    height: Kirigami.Units.gridUnit * 42
    minimumWidth: Kirigami.Units.gridUnit * 36
    minimumHeight: Kirigami.Units.gridUnit * 26
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.columnView.columnResizeMode: Kirigami.ColumnView.SingleColumn
    // Afterglow Files' night-violet ground, whatever colour scheme is in use.
    color: "#100b1c"
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.backgroundColor: "#100b1c"
    Kirigami.Theme.textColor: "#ece9f5"

    // Afterglow colours (the Ember Line taskbar's)
    readonly property color accent: "#8b5cf6"
    readonly property color magenta: "#d946ef"
    readonly property color ember: "#f97316"
    readonly property color ink: "#ece9f5"
    readonly property color muted: "#9a96b3"
    function tint(a) { return Qt.rgba(accent.r, accent.g, accent.b, a) }

    property string current: startPage || "home"
    property string query: ""
    property bool showMore: false
    readonly property var pages: ({
        home: homePage, display: displayPage, sound: soundPage, network: networkPage,
        bluetooth: bluetoothPage, appearance: appearancePage, notifications: notificationsPage,
        power: powerPage, games: gamesPage, about: aboutPage
    })

    Component { id: homePage; HomePage {} }
    Component { id: displayPage; DisplayPage {} }
    Component { id: soundPage; SoundPage {} }
    Component { id: networkPage; NetworkPage {} }
    Component { id: bluetoothPage; BluetoothPage {} }
    Component { id: appearancePage; AppearancePage {} }
    Component { id: notificationsPage; NotificationsPage {} }
    Component { id: powerPage; PowerPage {} }
    Component { id: gamesPage; GamesPage {} }
    Component { id: aboutPage; AboutPage {} }
    Component { id: resultsPage; ResultsPage {} }

    function openPage(name) {
        if (!pages[name]) name = "home"
        query = ""
        railSearch.text = ""
        current = name
    }
    function openItem(item) {
        if (item.page) openPage(item.page)
        else backend.openItem(item)
    }

    Connections {
        target: backend
        function onPageRequested(name) {
            win.openPage(name)
            win.show(); win.raise(); win.requestActivate()
        }
    }

    pageStack.initialPage: Kirigami.Page {
        padding: 0
        globalToolBarStyle: Kirigami.ApplicationHeaderStyle.None

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ------------------------------------------------------------ the rail
            Rectangle {
                id: railBox
                Layout.fillHeight: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 15
                gradient: Gradient {
                    GradientStop { position: 0; color: "#130d22" }
                    GradientStop { position: 1; color: "#0d0a16" }
                }

                // The sunset line down the rail's edge, like the taskbar's top edge.
                Rectangle {
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(0.545, 0.361, 0.965, 0.55) }
                        GradientStop { position: 0.6; color: Qt.rgba(0.851, 0.275, 0.937, 0.35) }
                        GradientStop { position: 1; color: Qt.rgba(0.976, 0.451, 0.086, 0.30) }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    anchors.rightMargin: Kirigami.Units.largeSpacing + 1
                    spacing: Kirigami.Units.largeSpacing

                    RowLayout {
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        spacing: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: "afterglow-lumen"
                            implicitWidth: Kirigami.Units.iconSizes.medium
                            implicitHeight: implicitWidth
                        }
                        QQC2.Label {
                            text: "Settings"
                            color: win.ink
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.35
                            font.weight: Font.DemiBold
                        }
                    }

                    Kirigami.SearchField {
                        id: railSearch
                        Layout.fillWidth: true
                        placeholderText: "Find a setting"
                        onTextChanged: win.query = text
                        Keys.onReturnPressed: {
                            var r = backend.search(text)
                            if (r.length) win.openItem(r[0])
                        }
                        Component.onCompleted: forceActiveFocus()
                    }

                    QQC2.ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 2

                            Repeater {
                                model: backend.sidebar
                                delegate: ColumnLayout {
                                    id: section
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    spacing: 2
                                    // KDE's extra modules start folded, under one "More settings" heading.
                                    readonly property bool firstMore: !!modelData.more && (index === 0 || !backend.sidebar[index - 1].more)
                                    visible: !modelData.more || win.showMore || firstMore

                                    QQC2.ToolButton {
                                        id: moreToggleButton
                                        visible: section.firstMore
                                        Layout.fillWidth: true
                                        Layout.topMargin: Kirigami.Units.largeSpacing
                                        text: "More settings"
                                        onClicked: win.showMore = !win.showMore
                                        contentItem: RowLayout {
                                            spacing: Kirigami.Units.smallSpacing
                                            QQC2.Label {
                                                text: "MORE SETTINGS"
                                                color: win.muted
                                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                                font.letterSpacing: 1.2
                                                font.weight: Font.DemiBold
                                                Layout.fillWidth: true
                                            }
                                            Kirigami.Icon {
                                                source: win.showMore ? "go-up-symbolic" : "go-down-symbolic"
                                                implicitWidth: Kirigami.Units.iconSizes.small
                                                implicitHeight: implicitWidth
                                                color: win.muted
                                                isMask: true
                                            }
                                        }
                                        background: Item {}
                                    }

                                    QQC2.Label {
                                        visible: section.modelData.title.length > 0 && (!section.modelData.more || win.showMore)
                                        text: section.modelData.more ? section.modelData.title : section.modelData.title.toUpperCase()
                                        color: win.muted
                                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                                        font.letterSpacing: section.modelData.more ? 0 : 1.2
                                        font.weight: Font.DemiBold
                                        Layout.topMargin: Kirigami.Units.largeSpacing
                                        Layout.leftMargin: Kirigami.Units.largeSpacing
                                        Layout.bottomMargin: 2
                                    }

                                    Repeater {
                                        model: (!section.modelData.more || win.showMore) ? section.modelData.items : []
                                        delegate: RailItem {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            item: modelData
                                            active: !win.query && modelData.page === win.current
                                            onClicked: win.openItem(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ the page
            Loader {
                id: pageLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: win.query.length ? resultsPage : (win.pages[win.current] || homePage)
            }
        }
    }

    // ---- "Keep these display settings?" (reverts by itself, like KDE)
    QQC2.Popup {
        id: keep
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        closePolicy: QQC2.Popup.NoAutoClose
        visible: backend.revertSeconds > 0
        padding: Kirigami.Units.largeSpacing * 2
        width: Math.min(win.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 24)
        background: Rectangle {
            radius: 18
            color: Kirigami.Theme.backgroundColor
            border.color: win.tint(0.6)
            border.width: 1
        }
        contentItem: ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Rectangle {
                    implicitWidth: Kirigami.Units.gridUnit * 3; implicitHeight: implicitWidth; radius: width / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: win.accent }
                        GradientStop { position: 1; color: win.magenta }
                    }
                    QQC2.Label {
                        anchors.centerIn: parent
                        text: backend.revertSeconds
                        color: "white"
                        font.pixelSize: parent.height * 0.42
                        font.weight: Font.Bold
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Kirigami.Heading { text: "Keep these display settings?"; level: 3; Layout.fillWidth: true; wrapMode: Text.Wrap }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.75
                        text: "If you can't see this properly, just wait: your old settings come back in "
                              + backend.revertSeconds + (backend.revertSeconds === 1 ? " second." : " seconds.")
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                QQC2.Button { text: "Go back"; icon.name: "edit-undo"; onClicked: backend.revertDisplay() }
                QQC2.Button { text: "Keep"; icon.name: "dialog-ok"; highlighted: true; onClicked: backend.keepDisplay() }
            }
        }
    }
}
