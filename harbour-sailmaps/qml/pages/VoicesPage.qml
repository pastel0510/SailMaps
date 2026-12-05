/*
 * VoicesPage — Piper voices for the UI language, from Piper's catalogue
 * (VoiceDownloader). Tap a voice to download it; the app speaks with it
 * from then on. Installed voices can be deleted.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"

Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property var dl: Backend.voiceDownloads
    // "Piper (fi_FI-harri-medium)" -> "fi_FI-harri-medium"
    readonly property string inUse: {
        var m = /^Piper \((.*)\)$/.exec(Speech.engine || "")
        return m ? m[1] : ""
    }

    function sizeText(bytes) {
        return qsTr("%1 MB").arg(Math.max(1, Math.round(bytes / 1048576)))
    }
    function qualityText(q) {
        return q === "x_low" ? qsTr("lowest quality")
             : q === "low" ? qsTr("low quality")
             : q === "medium" ? qsTr("medium quality")
             : q === "high" ? qsTr("high quality") : q
    }

    Component.onCompleted: if (dl && !dl.hasCatalogue) dl.refresh()

    SilicaListView {
        id: list
        anchors.fill: parent
        model: dl ? dl.voices : []
        currentIndex: -1

        PullDownMenu {
            busy: !!dl && dl.loading
            MenuItem {
                text: qsTr("Refresh the list")
                enabled: !!dl && !dl.loading
                onClicked: dl.refresh()
            }
        }

        header: Column {
            width: list.width
            PageHeader {
                title: qsTr("Voices")
                description: qsTr("Natural voices from the Piper project")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !!dl && dl.error !== ""
                wrapMode: Text.Wrap
                color: Theme.errorColor
                font.pixelSize: Theme.fontSizeSmall
                text: dl ? dl.error : ""
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeExtraSmall
                text: qsTr("A voice is spoken by the phone itself, with no network. Medium quality suits most phones.")
            }
            Item { width: 1; height: Theme.paddingLarge }
        }

        delegate: ListItem {
            id: item
            readonly property var voice: modelData
            readonly property bool isCurrent: !!dl && dl.current === voice.key
            contentHeight: Theme.itemSizeMedium
            menu: voice.installed && !isCurrent ? menuComponent : null

            Column {
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin
                          right: stateLabel.left; rightMargin: Theme.paddingMedium; verticalCenter: parent.verticalCenter }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: voice.name.charAt(0).toUpperCase() + voice.name.slice(1).replace(/_/g, " ")
                    color: item.highlighted || voice.installed ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: [voice.country, qualityText(voice.quality),
                           voice.speakers > 1 ? qsTr("%n speakers", "", voice.speakers) : ""]
                          .filter(function (s) { return !!s }).join(" · ")
                }
            }
            Label {
                id: stateLabel
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: item.isCurrent ? (dl.total > 0 ? Math.round(100 * dl.received / dl.total) + " %" : qsTr("starting"))
                    : voice.key === page.inUse ? qsTr("in use")
                    : voice.installed ? qsTr("installed")
                    : page.sizeText(voice.size)
            }
            onClicked: {
                if (item.isCurrent) dl.cancel()
                else if (!voice.installed && !dl.current) dl.download(voice.key)
            }
            Component {
                id: menuComponent
                ContextMenu {
                    MenuItem {
                        text: qsTr("Licence and credits")
                        onClicked: pageStack.push(Qt.resolvedUrl("LicenceTextPage.qml"),
                                                  { title: item.voice.name, body: dl.modelCard(item.voice.key) })
                    }
                    MenuItem {
                        text: qsTr("Delete")
                        onClicked: item.remorseAction(qsTr("Deleting"), function () { dl.remove(item.voice.key) })
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: !!dl && !dl.loading && list.count === 0
            text: dl && dl.hasCatalogue ? qsTr("No voices for this language") : qsTr("The voice list is not loaded")
            hintText: dl && dl.hasCatalogue ? "" : qsTr("Pull down to try again")
        }
        BusyIndicator {
            anchors.centerIn: parent
            size: BusyIndicatorSize.Large
            running: !!dl && dl.loading && list.count === 0
        }
        VerticalScrollDecorator {}
    }
}
