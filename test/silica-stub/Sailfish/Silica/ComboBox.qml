import QtQuick 2.6
Item {
    property var menu
    property int currentIndex: 0
    property var currentItem
    property string label
    property string description
    property string value
    property bool down: false
    property bool highlighted: false
    signal clicked()
    width: parent ? parent.width : 0
    height: 160
}
