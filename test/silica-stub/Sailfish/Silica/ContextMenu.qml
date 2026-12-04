import QtQuick 2.6
Item {
    property bool active: false
    property var container
    function show(item) {}
    function hide() {}
    default property alias _content: inner.data
    Column { id: inner; width: parent.width }
}
