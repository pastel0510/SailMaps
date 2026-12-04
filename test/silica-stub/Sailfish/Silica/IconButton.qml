import QtQuick 2.6
Item {
    property url icon
    property bool down: false
    property bool highlighted: false
    signal clicked()
    width: 96; height: 96
}
