/* AboutPage — version, data credits, and the services' terms. */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"

Page {
    allowedOrientations: Orientation.All
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge
            PageHeader { title: qsTr("About SailMaps") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                linkColor: Theme.highlightColor
                onLinkActivated: Qt.openUrlExternally(link)
                text: qsTr("Version %1").arg(typeof appVersion !== "undefined" ? appVersion : "") + "<br><br>"
                      + (Backend.comaps
                         ? qsTr("A native Sailfish OS map and navigation app in the spirit of CoMaps. "
                                + "Offline search and routing use the CoMaps core (Apache License 2.0), "
                                + "© CoMaps contributors and Organic Maps contributors; its maps come from "
                                + "the CoMaps project's servers.")
                         : qsTr("A native Sailfish OS map and navigation app in the spirit of CoMaps. "
                                + "It is an independent implementation, not a port, and shares no code with CoMaps."))
                      + "<br><br>"
                      + qsTr("Map data © OpenStreetMap contributors, available under the Open Database Licence.")
                      + " <a href=\"https://www.openstreetmap.org/copyright\">openstreetmap.org/copyright</a><br><br>"
                      + qsTr("Search by Photon (komoot) or Nominatim; routes by Valhalla or OSRM, on servers run by "
                             + "FOSSGIS and the OSM community, free and without guarantees. Offline maps, search and "
                             + "routing through OSM Scout Server.")
                      + "<br><br>MIT licence · <a href=\"https://github.com/pastel0510/SailMaps\">github.com/pastel0510/SailMaps</a>"
            }
        }
    }
}
