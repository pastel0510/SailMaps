import QtQuick 2.6
Item {
    property string label
    property string value
    property string description
    property bool down: false
    property bool highlighted: false
    signal clicked()
    width: parent ? parent.width : 0
    height: 110
}
