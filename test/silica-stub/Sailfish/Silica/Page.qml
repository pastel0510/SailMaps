import QtQuick 2.6
Item {
    property int orientation: 1
    property int allowedOrientations: 0
    property bool isPortrait: true
    property bool isLandscape: false
    property int status: 2                 // PageStatus.Active
    property bool backNavigation: true
    property bool forwardNavigation: true
    width: 1080; height: 2400
    default property alias _content: inner.data
    Item { id: inner; anchors.fill: parent }
}
