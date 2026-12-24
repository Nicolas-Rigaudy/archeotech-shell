import QtQuick
import "../../../../Commons" as Commons

Text {
    color: Commons.Appearance.colors.textPrimary
    font.family: Commons.Appearance.font.display
    font.capitalization: Commons.Appearance.font.displayCase
    font.weight: Font.Bold
    renderType: Text.CurveRendering
}
