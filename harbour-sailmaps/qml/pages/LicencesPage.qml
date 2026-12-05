/*
 * LicencesPage — every component this build ships, with its licence, where
 * its source is, and its licence texts (installed with the app). Which
 * components appear depends on the build (Licences, src/licences.cpp).
 */
import QtQuick 2.6
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property var lic: typeof Licences !== "undefined" ? Licences : null

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Licences") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                linkColor: Theme.highlightColor
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                onLinkActivated: Qt.openUrlExternally(link)
                text: qsTr("SailMaps is free software under the MIT licence. It includes the components below, "
                           + "each under its own licence. They come with no warranty, to the extent permitted by law.")
                      + (page.lic && page.lic.copyleft
                         ? " " + qsTr("Some are under the GNU GPL: you may share and change them under its terms. "
                                      + "Their complete source is published with every release at %1.")
                                .arg("<a href=\"https://github.com/pastel0510/SailMaps/releases\">github.com/pastel0510/SailMaps/releases</a>")
                         : "")
            }

            Repeater {
                model: page.lic ? page.lic.components : []
                delegate: Column {
                    width: column.width
                    readonly property var c: modelData
                    SectionHeader { text: c.name }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: c.licence + (c.role ? " · " + c.role : "")
                    }
                    Label {
                        visible: !!c.source
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.WrapAnywhere
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: qsTr("Source: %1").arg(c.source)
                    }
                    Repeater {
                        model: c.files
                        delegate: BackgroundItem {
                            width: column.width
                            height: Theme.itemSizeExtraSmall
                            Label {
                                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin
                                          right: parent.right; rightMargin: Theme.horizontalPageMargin
                                          verticalCenter: parent.verticalCenter }
                                truncationMode: TruncationMode.Fade
                                font.pixelSize: Theme.fontSizeSmall
                                text: modelData.title
                            }
                            onClicked: pageStack.push(Qt.resolvedUrl("LicenceTextPage.qml"),
                                                      { title: c.name, path: modelData.path })
                        }
                    }
                }
            }

            SectionHeader { text: qsTr("Data") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                linkColor: Theme.highlightColor
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                onLinkActivated: Qt.openUrlExternally(link)
                text: qsTr("Map data and offline maps © OpenStreetMap contributors, under the Open Database Licence (%1). "
                           + "Map tiles are credited on the map. Piper voices are downloaded from the Piper project "
                           + "and each has its own licence, shown on the Voices page.")
                      .arg("<a href=\"https://www.openstreetmap.org/copyright\">openstreetmap.org/copyright</a>")
            }
        }
        VerticalScrollDecorator {}
    }
}
