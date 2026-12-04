import QtQuick 2.6
Item {
    property string text
    property bool down: false
    property bool highlighted: false
    property color color: "white"
    signal clicked()
    width: 300; height: 160
}
