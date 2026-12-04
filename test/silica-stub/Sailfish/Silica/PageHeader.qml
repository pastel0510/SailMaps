import QtQuick 2.6
Item {
    property string title
    property string description
    property int wrapMode: 0
    property alias extraContent: extra.data
    width: parent ? parent.width : 0
    height: 200
    Item { id: extra; anchors.fill: parent }
}
