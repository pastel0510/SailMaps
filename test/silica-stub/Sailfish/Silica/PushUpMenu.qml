import QtQuick 2.6
Item {
    property bool busy: false
    property bool active: false
    property real topMargin: 0
    property real bottomMargin: 0
    property var background
    property var menuIndicator
    property bool quickSelect: false
    function close(immediate) {}
    default property alias _content: inner.data
    Column { id: inner; width: parent ? parent.width : 0 }
}
