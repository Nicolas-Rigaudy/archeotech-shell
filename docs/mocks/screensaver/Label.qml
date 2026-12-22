import QtQuick
import "../../../Commons" as Commons
Text {
    property bool sub: false
    color: sub ? Commons.Appearance.colors.textSecondary : Commons.Appearance.colors.textPrimary
    font.family: Commons.Appearance.font.family
    font.pixelSize: sub ? Commons.Appearance.font.sizeSm : Commons.Appearance.font.sizeMd
    elide: Text.ElideRight
}
