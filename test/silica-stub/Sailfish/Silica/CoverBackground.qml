import QtQuick 2.6
Item {
    property bool active: true
    property real dimmerOpacity: 0
    width: 532; height: 745
    default property alias _content: inner.data
    Item { id: inner; anchors.fill: parent }
}
