/*
 * BookmarksPage — saved places, grouped by category, nearest-first within a
 * group is not attempted: categories are what CoMaps users organise by.
 * ContextMenu to rename or delete; delete is a remorse item, not a dialog.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../api/Db.js" as Db
import "../js/Geo.js" as Geo

Page {
    id: page
    allowedOrientations: Orientation.All
    signal placeChosen(var place)

    // A ListModel, not a JS array: list sections only work on model roles.
    ListModel { id: items }
    function reload() {
        items.clear()
        var bs = Db.bookmarks()
        for (var i = 0; i < bs.length; i++) items.append(bs[i])
    }
    Component.onCompleted: reload()

    SilicaListView {
        id: list
        anchors.fill: parent
        header: PageHeader { title: qsTr("Bookmarks") }
        model: items

        section.property: "category"
        section.delegate: SectionHeader { text: section || qsTr("Uncategorised") }

        delegate: ListItem {
            id: item
            contentHeight: Theme.itemSizeMedium
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Edit")
                    onClicked: {
                        var d = pageStack.push(Qt.resolvedUrl("BookmarkDialog.qml"),
                                                { bookmark: { id: model.id, name: model.name, category: model.category, note: model.note } })
                        d.accepted.connect(page.reload)
                    }
                }
                MenuItem {
                    text: qsTr("Delete")
                    // Past tense: the remorse presents the action as done, with undo.
                    onClicked: { var id = model.id; item.remorseAction(qsTr("Deleted"), function () { Db.removeBookmark(id); page.reload() }) }
                }
            }
            Column {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    text: model.name || Geo.formatCoordinates(model.lat, model.lon)
                    truncationMode: TruncationMode.Fade
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: (Backend.hasPosition
                           ? Geo.formatDistance(Geo.distance({ lat: Backend.lat, lon: Backend.lon }, { lat: model.lat, lon: model.lon }), Backend.settings.units) + " · "
                           : "") + (model.note || Geo.formatCoordinates(model.lat, model.lon))
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }
            onClicked: {
                page.placeChosen({ id: "bookmark:" + model.id, name: model.name, label: model.note,
                                   lat: model.lat, lon: model.lon, bounds: null, category: "", address: {} })
                pageStack.pop()
            }
        }

        ViewPlaceholder {
            enabled: items.count === 0
            text: qsTr("No bookmarks yet")
            hintText: qsTr("Long-press the map or open a search result, then Save")
        }
        VerticalScrollDecorator {}
    }
}
