import QtQuick 2.6
// Stub: the same public API as Silica's CoverPlaceholder (icon.source, text).
// `icon` holds the URL without loading it: app icons are installed under
// /usr/share/icons on the device, which a desktop test run does not have.
Item {
    anchors.fill: parent
    property alias icon: iconRef
    property alias text: label.text
    PlaceholderIconStub { id: iconRef }
    Text { id: label }
}
