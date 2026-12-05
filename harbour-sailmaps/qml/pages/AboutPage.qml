/* AboutPage — version, data credits, and the services' terms. */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"

Page {
    allowedOrientations: Orientation.All
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        PullDownMenu {
            MenuItem {
                text: qsTr("Licences")
                onClicked: pageStack.push(Qt.resolvedUrl("LicencesPage.qml"))
            }
        }
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge
            PageHeader { title: qsTr("About SailMaps") }
            // The same notice as at the top of README.md and in every release's notes.
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeSmall
                text: "<b>" + qsTr("AI usage notice.") + "</b> "
                      + qsTr("Most of SailMaps, including its code, was written with an AI coding assistant "
                             + "(Claude Code), and not all of it has been reviewed by a person. It is tested "
                             + "automatically but has been run on phones only a little. Do not rely on it alone "
                             + "to find your way where that could be unsafe.")
            }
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
                      + (typeof builtInVoices !== "undefined" && builtInVoices
                         ? "<br><br>" + qsTr("Voices run on sherpa-onnx (Apache License 2.0) and ONNX Runtime (MIT), "
                                             + "with espeak-ng (GNU GPL 3.0 or later) for pronunciation; voices from "
                                             + "the Piper project, each under its own licence.")
                         : "")
                      + "<br><br>" + qsTr("Free software under the MIT licence. Pull down for the licences of everything included.")
                      + "<br><a href=\"https://github.com/pastel0510/SailMaps\">github.com/pastel0510/SailMaps</a>"
            }
        }
    }
}
