import QtQuick 2.6
Item {
    property bool down: false
    property bool highlighted: false
    property bool menuOpen: false
    property real contentHeight: 120
    property var menu
    property bool showMenuOnPressAndHold: true
    signal clicked()
    function remorseAction(text, cb, timeout) { if (cb) cb() }
    function openMenu() {}
    function hideMenu() {}
    width: parent ? parent.width : 0
    height: contentHeight
    MouseArea { anchors.fill: parent; onClicked: parent.clicked() }
}
