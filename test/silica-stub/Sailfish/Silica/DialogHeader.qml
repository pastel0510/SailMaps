import QtQuick 2.6
Item {
    property string title
    property string acceptText
    property string cancelText
    property bool acceptTextVisible: true
    property var dialog
    property alias extraContent: extra.data
    width: parent ? parent.width : 0
    height: 200
    Item { id: extra; anchors.fill: parent }
}
