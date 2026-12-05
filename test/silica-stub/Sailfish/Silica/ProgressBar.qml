import QtQuick 2.6
// Silica's ProgressBar: the properties of Sailfish.Silica 1.0's ProgressBar.qml.
Item {
    property real minimumValue: 0
    property real maximumValue: 1
    property real value: 0
    property real progressValue: value
    property string valueText
    property string label
    property bool indeterminate: false
    property bool highlighted: false
    property real leftMargin: 0
    property real rightMargin: 0
    width: parent ? parent.width : 0
    height: 120
}
