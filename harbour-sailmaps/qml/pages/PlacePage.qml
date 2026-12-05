/*
 * PlacePage — everything known about a place: address, coordinates,
 * category, distance; save it, share it, route to it.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../api/Db.js" as Db
import "../js/Geo.js" as Geo

Page {
    id: page
    allowedOrientations: Orientation.All
    property var place

    readonly property string coords: place ? Geo.formatCoordinates(place.lat, place.lon, 6) : ""

    function addressLines() {
        var a = (place && place.address) || {}
        var lines = []
        var street = [a.street, a.housenumber].filter(function (x) { return !!x }).join(" ")
        if (street) lines.push(street)
        var city = [a.postcode, a.city].filter(function (x) { return !!x }).join(" ")
        if (city) lines.push(city)
        if (a.country) lines.push(a.country)
        return lines.join("\n")
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Copy coordinates")
                onClicked: Clipboard.text = page.coords
            }
            MenuItem {
                text: qsTr("Save as bookmark")
                visible: !!page.place && !Db.bookmarkAt(page.place.lat, page.place.lon)
                onClicked: Db.addBookmark({ name: page.place.name, lat: page.place.lat, lon: page.place.lon,
                                            category: "", note: page.place.label || "" })
            }
            MenuItem {
                text: qsTr("Route here")
                enabled: Backend.hasPosition
                onClicked: {
                    Backend.requestRoute(page.place, {})
                    pageStack.pop()
                }
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.place ? page.place.name : ""
                description: page.place && page.place.category ? page.place.category.replace("/", " · ") : ""
            }
            DetailItem { label: qsTr("Address"); value: page.addressLines(); visible: value.length > 0 }
            DetailItem { label: qsTr("Coordinates"); value: page.coords }
            DetailItem {
                label: qsTr("Distance")
                visible: Backend.hasPosition
                value: Backend.hasPosition && page.place
                       ? Geo.formatDistance(Geo.distance({ lat: Backend.lat, lon: Backend.lon }, page.place), Backend.settings.units)
                         + " " + Geo.compassPoint(Geo.bearing({ lat: Backend.lat, lon: Backend.lon }, page.place))
                       : ""
            }
            DetailItem {
                label: qsTr("Phone")
                visible: !!(page.place && page.place.phone)
                value: page.place && page.place.phone ? page.place.phone : ""
            }
            DetailItem {
                label: qsTr("Website")
                visible: !!(page.place && page.place.website)
                value: page.place && page.place.website ? page.place.website : ""
            }
            DetailItem {
                label: qsTr("OpenStreetMap")
                visible: !!(page.place && /^osm:/.test(page.place.id))
                value: page.place ? String(page.place.id).replace("osm:", "") : ""
            }
            DetailItem { label: qsTr("Source"); value: page.place && page.place.source ? page.place.source : "" ; visible: value.length > 0 }
        }
        VerticalScrollDecorator {}
    }
}
