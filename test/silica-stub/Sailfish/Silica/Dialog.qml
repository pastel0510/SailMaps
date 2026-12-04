import QtQuick 2.6
Item {
    property int allowedOrientations: 0
    property bool canAccept: true
    property bool acceptDestination
    property int acceptDestinationAction
    property int status: 2
    property bool isPortrait: true
    property int result: 0
    signal accepted(); signal rejected(); signal done(int result)
    function accept() { accepted() }
    function reject() { rejected() }
    width: 1080; height: 2400
    default property alias _content: inner.data
    Item { id: inner; anchors.fill: parent }
}
