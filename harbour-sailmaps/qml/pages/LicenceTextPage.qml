/* LicenceTextPage — one licence file, as plain text. */
import QtQuick 2.6
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    property string title
    // Relative to the app's install directory (Licences.text checks it).
    property string path
    // A licence text read by the caller instead (voice model cards).
    property string body

    readonly property string shown: body !== "" ? body
                                   : (typeof Licences !== "undefined" && Licences && path ? Licences.text(path) : "")

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        Column {
            id: column
            width: parent.width
            PageHeader { title: page.title; description: page.path }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor
                text: page.shown !== "" ? page.shown : qsTr("The licence text is missing from this installation.")
            }
        }
        VerticalScrollDecorator {}
    }
}
