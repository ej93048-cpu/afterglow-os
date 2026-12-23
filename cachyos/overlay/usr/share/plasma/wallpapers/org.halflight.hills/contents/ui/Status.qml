// Network and sound in the corner of the lock screen. KDE shows the battery with the password box.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.plasma.private.volume as Volume

Row {
    spacing: Kirigami.Units.gridUnit
    PlasmaNM.ConnectionIcon { id: network }
    component Glyph: Kirigami.Icon {
        width: Kirigami.Units.iconSizes.smallMedium
        height: width
        isMask: true
        color: "#dfe6eb"
    }
    Glyph { source: network.connectionIcon }
    Glyph {
        readonly property var sink: Volume.PreferredDevice.sink
        visible: !!sink
        source: !sink ? "" : sink.muted || sink.volume === 0 ? "audio-volume-muted" : "audio-volume-high"
    }
}
