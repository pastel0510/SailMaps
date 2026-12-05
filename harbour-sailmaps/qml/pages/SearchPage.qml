/*
 * SearchPage — one search field; recent places below it while empty.
 *
 * Search-as-you-type only for geocoders built for it (Photon, OSM Scout
 * Server). Nominatim's usage policy forbids autocomplete, so with it the
 * search runs on Enter only. Results are emitted to MapPage, which shows
 * them as pins.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../api/Db.js" as Db
import "../js/Geo.js" as Geo

Page {
    id: page
    allowedOrientations: Orientation.All

    property var near: null
    property string initialQuery: ""
    property var results: []
    property var recents: Db.recents()
    property bool busy: false
    property string error: ""
    property bool searched: false
    property var _req: null

    signal placesChosen(var places)

    function run(q) {
        if (_req) _req.cancel()
        q = q.trim()
        if (!q) { results = []; busy = false; searched = false; error = ""; return }
        busy = true
        error = ""
        _req = Backend.search(q, near, function (places) {
            _req = null
            busy = false
            searched = true
            results = places
        }, function (msg) {
            _req = null
            busy = false
            searched = true
            results = []
            error = msg
        })
    }

    function choose(list, index) {
        var p = list[index]
        Db.addRecent(p)
        placesChosen([p])
        pageStack.pop()
    }

    // Debounce typing: one request when the user pauses, not per keystroke.
    Timer {
        id: typing
        interval: 450
        onTriggered: page.run(field.text)
    }

    SilicaListView {
        id: list
        anchors.fill: parent

        PullDownMenu {
            busy: page.busy
            MenuItem {
                text: qsTr("Show all results on the map")
                enabled: page.results.length > 1
                onClicked: { page.placesChosen(page.results); pageStack.pop() }
            }
            MenuItem {
                text: qsTr("Clear history")
                visible: page.recents.length > 0
                onClicked: { Db.clearRecents(); page.recents = [] }
            }
        }

        header: Column {
            width: list.width
            PageHeader { title: qsTr("Search") }
            SearchField {
                id: field
                width: parent.width
                // Short: Silica's SearchField clips a longer one (seen in test/silica-run).
                // Typed coordinates work too.
                placeholderText: qsTr("Place or address")
                inputMethodHints: Qt.ImhNoPredictiveText
                text: page.initialQuery
                focus: page.initialQuery.length === 0
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: { typing.stop(); page.run(text) }
                onTextChanged: {
                    if (Backend.autocompletes()) typing.restart()
                    else if (!text) page.run("")
                }
                Component.onCompleted: { if (text) page.run(text) }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.error.length > 0
                text: page.error
                color: Theme.errorColor
                wrapMode: Text.Wrap
            }
            SectionHeader {
                text: qsTr("Recent")
                visible: !page.searched && page.recents.length > 0 && field.text.length === 0
            }
        }

        model: page.searched || page.results.length ? page.results : page.recents
        delegate: ListItem {
            contentHeight: Theme.itemSizeMedium
            Column {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x - distance.width
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    text: modelData.name
                    truncationMode: TruncationMode.Fade
                    color: highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: modelData.label || ""
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }
            Label {
                id: distance
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                text: Backend.hasPosition
                      ? Geo.formatDistance(Geo.distance({ lat: Backend.lat, lon: Backend.lon }, modelData), Backend.settings.units)
                      : ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }
            onClicked: page.choose(list.model, index)
        }

        ViewPlaceholder {
            enabled: page.searched && !page.busy && page.results.length === 0 && page.error.length === 0
            text: qsTr("Nothing found")
            hintText: Backend.autocompletes() ? "" : qsTr("Press Enter to search")
        }
        VerticalScrollDecorator {}
    }
}
