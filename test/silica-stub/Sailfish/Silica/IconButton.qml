import QtQuick 2.6
// Stub, matching the real IconButton.qml in the public Silica mirror:
// `icon` is an alias to the (Highlight)Image, `highlighted` defaults to down.
MouseArea {
    property alias icon: image
    property bool down: pressed && containsMouse
    property bool highlighted: down
    width: 96; height: 96
    Image { id: image; property bool highlighted: false }
}
