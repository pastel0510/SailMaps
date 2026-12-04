import QtQuick 2.6
Item {
    property real minimumValue: 0
    property real maximumValue: 1
    property real stepSize: 0
    property real value: 0
    property real sliderValue: value
    property bool handleVisible: true
    property string valueText
    property string label
    property bool down: false
    property bool highlighted: false
    property real leftMargin: 0
    property real rightMargin: 0
    signal released()
    signal pressed()
    width: parent ? parent.width : 0
    height: 200
}
