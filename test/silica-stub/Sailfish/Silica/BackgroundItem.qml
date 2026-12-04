import QtQuick 2.6
Item {
    property bool down: false
    property bool highlighted: false
    property color highlightedColor: "#8a5cf5"
    property real contentHeight: 120
    property real contentWidth: width
    signal clicked()
    width: parent ? parent.width : 0
    height: contentHeight
    MouseArea { anchors.fill: parent; onClicked: parent.clicked() }
}
