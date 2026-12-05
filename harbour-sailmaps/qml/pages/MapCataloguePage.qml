/*
 * MapCataloguePage — every map CoMaps publishes for this build's map
 * series, grouped by country, with a search field. Tapping a map queues
 * its download (MapDownloader).
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"

Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property var dl: Backend.mapDownloads
    property string filter: ""

    // Names of installed maps, for the "installed" mark.
    readonly property var installed: {
        var m = {}
        var maps = Backend.comaps ? Backend.comaps.maps : []
        for (var i = 0; i < maps.length; i++) m[maps[i].name] = maps[i].version
        return m
    }

    function matches(e, f) {
        if (!f) return true
        f = f.toLowerCase()
        return e.name.toLowerCase().indexOf(f) !== -1 || e.group.toLowerCase().indexOf(f) !== -1
    }

    ListModel { id: shown }
    function refill() {
        shown.clear()
        var all = dl ? dl.catalogue : []
        for (var i = 0; i < all.length; i++)
            if (matches(all[i], filter)) shown.append(all[i])
    }
    onFilterChanged: refill()
    Component.onCompleted: refill()

    SilicaListView {
        id: list
        anchors.fill: parent
        model: shown
        currentIndex: -1

        header: Column {
            width: list.width
            PageHeader {
                title: qsTr("Download maps")
                description: dl ? qsTr("Maps of %1 from CoMaps").arg(dl.mapSeries) : ""
            }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Country or region")
                inputMethodHints: Qt.ImhNoPredictiveText
                onTextChanged: page.filter = text.trim()
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: focus = false
            }
        }

        section.property: "group"
        section.delegate: SectionHeader { text: section }

        delegate: ListItem {
            id: item
            contentHeight: Theme.itemSizeSmall
            readonly property bool isInstalled: page.installed[model.id] !== undefined
            readonly property bool isCurrent: !!dl && dl.current === model.id
            readonly property bool isQueued: !!dl && dl.queue.indexOf(model.id) !== -1
            Label {
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin
                          right: stateLabel.left; rightMargin: Theme.paddingMedium; verticalCenter: parent.verticalCenter }
                truncationMode: TruncationMode.Fade
                text: model.name
                color: item.highlighted || item.isInstalled ? Theme.highlightColor : Theme.primaryColor
            }
            Label {
                id: stateLabel
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: item.isCurrent ? (dl.total > 0 ? Math.round(100 * dl.received / dl.total) + " %" : qsTr("starting"))
                    : item.isQueued ? qsTr("waiting")
                    : item.isInstalled ? (page.installed[model.id] < dl.dataVersion ? qsTr("update") : qsTr("installed"))
                    : qsTr("%1 MB").arg(Math.max(1, Math.round(model.size / 1048576)))
            }
            onClicked: {
                if (item.isCurrent || item.isQueued) dl.cancel(model.id)
                else if (!item.isInstalled || page.installed[model.id] < dl.dataVersion) dl.download(model.id)
            }
        }
        VerticalScrollDecorator {}
    }
}
