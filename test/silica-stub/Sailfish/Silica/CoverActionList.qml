import QtQuick 2.6
Item {
    property bool enabled: true
    property int iconBackground: 0
    default property alias _content: inner.data
    Item { id: inner }
}
