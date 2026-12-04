import QtQuick 2.6
Item {
    property var initialPage
    property var cover
    property int allowedOrientations: 0
    property int defaultAllowedOrientations: 0
    function activate() {}
    function deactivate() {}
    width: 1080; height: 2400
    default property alias _content: inner.data
    Item { id: inner; anchors.fill: parent }
}
