import QtQuick 2.6
// Stub. `color` and `down` are in the real Button.qml; `preferredWidth` is
// attested in shipped apps (Pure Maps, OSM Scout). No `highlighted`: it is not
// attested, so the stub must not accept it either.
MouseArea {
    property string text
    property bool down: pressed && containsMouse
    property color color: "white"
    property real preferredWidth: 300
    width: preferredWidth; height: 160
}
