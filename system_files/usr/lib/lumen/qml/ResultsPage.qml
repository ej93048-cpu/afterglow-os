import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// What the rail's search finds: our pages first, then KDE modules.
Kirigami.ScrollablePage {
    id: page
    title: "Search"
    padding: Kirigami.Units.largeSpacing * 3
    readonly property var results: backend.search(applicationWindow().query)

    ColumnLayout {
        spacing: 2
        Kirigami.Heading {
            text: "Results for “" + applicationWindow().query + "”"
            level: 2
            Layout.fillWidth: true
            elide: Text.ElideRight
            Layout.bottomMargin: Kirigami.Units.largeSpacing
        }
        QQC2.Label {
            visible: page.results.length === 0
            text: "Nothing matches. Try another word, like “mouse”, “Hz” or “password”."
            opacity: 0.7
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Repeater {
            model: page.results
            delegate: QQC2.ItemDelegate {
                required property var modelData
                Layout.fillWidth: true
                onClicked: applicationWindow().openItem(modelData)
                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Loader {
                        sourceComponent: modelData.own ? bubble : plain
                        Component { id: bubble; IconBubble { name: modelData.icon; size: Kirigami.Units.iconSizes.medium + 4 } }
                        Component { id: plain; Kirigami.Icon { source: modelData.icon; implicitWidth: Kirigami.Units.iconSizes.medium + 4; implicitHeight: implicitWidth; fallback: "preferences-system" } }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        QQC2.Label { text: modelData.name; Layout.fillWidth: true; elide: Text.ElideRight }
                        QQC2.Label {
                            text: modelData.description || (modelData.own ? "" : "More settings")
                            visible: text.length > 0
                            opacity: 0.6; font: Kirigami.Theme.smallFont
                            Layout.fillWidth: true; elide: Text.ElideRight
                        }
                    }
                    Kirigami.Icon {
                        source: modelData.page ? "go-next" : "window-new"
                        implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth; opacity: 0.5
                    }
                }
            }
        }
    }
}
