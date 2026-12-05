/*
 * OfflineMapsPage — the CoMaps maps on the phone: what is installed, what is
 * downloading, updates, deletes. Only reachable in CONFIG+=comaps builds
 * (MenuPage). Search and routing on these maps are the "Offline maps
 * (CoMaps)" providers in Settings; this page offers to switch to them.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"

Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property var engine: Backend.comaps
    readonly property var dl: Backend.mapDownloads
    readonly property bool usingOffline: Backend.geocoderId === "comaps" && Backend.routerId === "comaps"

    function mb(bytes) { return qsTr("%1 MB").arg(Math.max(1, Math.round(bytes / 1048576))) }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: engine ? engine.maps : []

        PullDownMenu {
            MenuItem {
                text: qsTr("Download maps")
                onClicked: pageStack.push(Qt.resolvedUrl("MapCataloguePage.qml"))
            }
        }

        header: Column {
            width: list.width
            PageHeader { title: qsTr("Offline maps") }

            Label {
                // The data files did not load: a packaging problem, not the user's.
                visible: !!engine && engine.error !== ""
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.errorColor
                text: qsTr("The offline engine did not start: %1").arg(engine ? engine.error : "")
            }

            // The download in progress.
            BackgroundItem {
                visible: !!dl && dl.current !== ""
                height: visible ? progress.height + Theme.paddingLarge : 0
                ProgressBar {
                    id: progress
                    width: parent.width
                    minimumValue: 0
                    maximumValue: dl && dl.total > 0 ? dl.total : 1
                    value: dl ? dl.received : 0
                    label: dl && dl.current
                           ? qsTr("Downloading %1").arg(dl.nameOf(dl.current))
                             + (dl.queue.length ? " · " + qsTr("%n more waiting", "", dl.queue.length) : "")
                           : ""
                    valueText: dl && dl.total > 0 ? Math.round(100 * dl.received / dl.total) + " %" : ""
                }
                onClicked: if (dl) dl.cancel(dl.current)
            }

            Button {
                visible: list.count > 0 && !page.usingOffline
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Use for search and routes")
                onClicked: {
                    Backend.setSetting("geocoder", "comaps")
                    Backend.setSetting("router", "comaps")
                }
            }
            Item { width: 1; height: Theme.paddingMedium }
        }

        ViewPlaceholder {
            enabled: list.count === 0 && !!engine && engine.ready
            text: qsTr("No offline maps")
            hintText: qsTr("Pull down to download maps. Search and routes then work without a network.")
        }

        delegate: ListItem {
            id: item
            contentHeight: Theme.itemSizeMedium
            readonly property bool outdated: !!dl && modelData.version < dl.dataVersion
            menu: ContextMenu {
                MenuItem {
                    visible: item.outdated
                    text: qsTr("Update")
                    onClicked: dl.download(modelData.name)
                }
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: item.remorseAction(qsTr("Deleting"), function () { dl.remove(modelData.name) })
                }
            }
            Column {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: dl ? dl.nameOf(modelData.name) : modelData.name
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: item.outdated ? Theme.highlightColor : Theme.secondaryColor
                    text: page.mb(modelData.size) + " · "
                          + (item.outdated ? qsTr("update available") : qsTr("version %1").arg(modelData.version))
                }
            }
        }
        VerticalScrollDecorator {}
    }

    Connections {
        target: dl
        ignoreUnknownSignals: true
        onFailed: errorBanner.show(qsTr("%1: %2").arg(dl.nameOf(id)).arg(message))
    }

    // A failed download stays visible until tapped.
    BackgroundItem {
        id: errorBanner
        property string text: ""
        function show(t) { text = t; visible = true }
        visible: false
        anchors.bottom: parent.bottom
        width: parent.width
        height: errorLabel.height + 2 * Theme.paddingMedium
        Rectangle { anchors.fill: parent; color: Theme.rgba(Theme.highlightDimmerColor, 0.9) }
        Label {
            id: errorLabel
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            anchors.verticalCenter: parent.verticalCenter
            wrapMode: Text.Wrap
            color: Theme.errorColor
            text: errorBanner.text
        }
        onClicked: visible = false
    }
}
