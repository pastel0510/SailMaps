import QtQuick 2.6
// Stub of Silica's DetailItem (label/value pair; attested in OSM Scout).
Item {
    property string label
    property string value
    property real leftMargin
    property real rightMargin
    width: parent ? parent.width : 540
    height: 80
}
