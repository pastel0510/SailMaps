import QtQuick 2.6
Item {
    property string text
    property string label
    property string placeholderText
    property color color: "white"
    property color placeholderColor: "grey"
    property int inputMethodHints: 0
    property bool errorHighlight: false
    property bool labelVisible: true
    property bool readOnly: false
    property var validator
    property string acceptableInput
    signal clicked()
    width: parent ? parent.width : 0
    height: 160
}
