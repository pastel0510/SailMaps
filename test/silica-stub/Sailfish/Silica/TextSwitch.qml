import QtQuick 2.6
Item {
    property string text
    property string description
    property bool checked: false
    property bool automaticCheck: true
    property bool busy: false
    property bool down: false
    property bool highlighted: false
    signal clicked()
    width: parent ? parent.width : 0
    height: 160
}
