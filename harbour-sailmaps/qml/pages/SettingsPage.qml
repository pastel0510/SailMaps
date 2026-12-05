/*
 * SettingsPage — map style, search and routing services, units, guidance.
 * No theme or colour options: the ambience decides (as in NzbSail).
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../api/Providers.js" as Providers
import "../js/TileSources.js" as TileSources

Page {
    id: page
    allowedOrientations: Orientation.All
    readonly property var s: Backend.settings


    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Settings") }

            SectionHeader { text: qsTr("Map") }
            ComboBox {
                id: tiles
                label: qsTr("Map style")
                readonly property var ids: TileSources.ids(typeof vectorMapsAvailable !== "undefined" && vectorMapsAvailable).concat(["custom"])
                currentIndex: Math.max(0, ids.indexOf(page.s.tileSource))
                menu: ContextMenu {
                    Repeater {
                        model: tiles.ids
                        MenuItem { text: modelData === "custom" ? qsTr("Custom") : TileSources.source(modelData).name }
                    }
                }
                onCurrentIndexChanged: if (ids[currentIndex] !== page.s.tileSource) Backend.setSetting("tileSource", ids[currentIndex])
                description: page.s.tileSource === "osmscout" || page.s.tileSource === "osmscout-vector"
                             ? qsTr("Needs OSM Scout Server running, with maps downloaded in it")
                             : qsTr("Online. Tiles you have seen stay cached for offline use")
            }
            TextField {
                width: parent.width
                visible: page.s.tileSource === "custom"
                label: qsTr("Tile URL with {z}, {x}, {y}")
                placeholderText: "https://…/{z}/{x}/{y}.png"
                text: page.s.customTileUrl
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                onActiveFocusChanged: if (!activeFocus) Backend.setSetting("customTileUrl", text.trim())
            }

            SectionHeader { text: qsTr("Search") }
            ComboBox {
                id: geo
                label: qsTr("Search service")
                readonly property var ids: Providers.ids(Providers.GEOCODERS, Backend.caps)
                currentIndex: Math.max(0, ids.indexOf(page.s.geocoder))
                menu: ContextMenu {
                    Repeater { model: geo.ids; MenuItem { text: Providers.GEOCODERS[modelData].name } }
                }
                onCurrentIndexChanged: if (ids[currentIndex] !== page.s.geocoder) Backend.setSetting("geocoder", ids[currentIndex])
            }
            TextField {
                width: parent.width
                visible: page.s.geocoder !== "comaps"
                label: qsTr("Server address (empty for the default)")
                placeholderText: Providers.GEOCODERS[page.s.geocoder] ? Providers.GEOCODERS[page.s.geocoder].baseUrl : ""
                text: page.s.geocoderUrl
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                onActiveFocusChanged: if (!activeFocus) Backend.setSetting("geocoderUrl", text.trim())
            }

            SectionHeader { text: qsTr("Routing") }
            ComboBox {
                id: rt
                label: qsTr("Routing service")
                readonly property var ids: Providers.ids(Providers.ROUTERS, Backend.caps)
                currentIndex: Math.max(0, ids.indexOf(page.s.router))
                menu: ContextMenu {
                    Repeater { model: rt.ids; MenuItem { text: Providers.ROUTERS[modelData].name } }
                }
                onCurrentIndexChanged: if (ids[currentIndex] !== page.s.router) Backend.setSetting("router", ids[currentIndex])
                description: page.s.router === "osrm"
                             ? qsTr("OSRM gives no spoken instructions in your language; Valhalla does")
                             : page.s.router === "comaps"
                               ? qsTr("Uses the maps downloaded in Offline maps; avoid options are not used yet")
                               : ""
            }
            TextField {
                width: parent.width
                visible: page.s.router !== "comaps"
                label: qsTr("Server address (empty for the default)")
                placeholderText: Providers.ROUTERS[page.s.router] ? Providers.ROUTERS[page.s.router].baseUrl : ""
                text: page.s.routerUrl
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                onActiveFocusChanged: if (!activeFocus) Backend.setSetting("routerUrl", text.trim())
            }
            TextSwitch {
                text: qsTr("Avoid tolls")
                checked: page.s.avoidTolls
                onCheckedChanged: if (checked !== page.s.avoidTolls) Backend.setSetting("avoidTolls", checked)
            }
            TextSwitch {
                text: qsTr("Avoid motorways")
                checked: page.s.avoidHighways
                onCheckedChanged: if (checked !== page.s.avoidHighways) Backend.setSetting("avoidHighways", checked)
            }
            TextSwitch {
                text: qsTr("Avoid ferries")
                checked: page.s.avoidFerries
                onCheckedChanged: if (checked !== page.s.avoidFerries) Backend.setSetting("avoidFerries", checked)
            }

            SectionHeader { text: qsTr("Offline maps"); visible: !!Backend.comaps }
            TextField {
                width: parent.width
                visible: !!Backend.comaps
                label: qsTr("Map download server (empty for CoMaps' servers)")
                placeholderText: "https://…/"
                text: page.s.mapServer
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                onActiveFocusChanged: if (!activeFocus) Backend.setSetting("mapServer", text.trim())
            }

            SectionHeader { text: qsTr("Navigation") }
            ComboBox {
                label: qsTr("Units")
                currentIndex: page.s.units === "imperial" ? 1 : 0
                menu: ContextMenu {
                    MenuItem { text: qsTr("Metric") }
                    MenuItem { text: qsTr("Imperial") }
                }
                onCurrentIndexChanged: {
                    var u = currentIndex === 1 ? "imperial" : "metric"
                    if (u !== page.s.units) Backend.setSetting("units", u)
                }
            }
            TextSwitch {
                text: qsTr("Voice prompts")
                enabled: Backend.voiceAvailable
                checked: page.s.voice && Backend.voiceAvailable
                description: Backend.voiceAvailable
                             ? qsTr("Spoken with %1").arg(Speech.engine)
                             : Backend.voiceDownloads ? qsTr("Download a voice to hear prompts")
                             : (chumBuild ? qsTr("Install espeak-ng from Chum to hear prompts")
                                          : qsTr("Sailfish OS offers store apps no speech engine; prompts are shown on screen"))
                onCheckedChanged: if (Backend.voiceAvailable && checked !== page.s.voice) Backend.setSetting("voice", checked)
            }
            ValueButton {
                // Voices build, or Chum with piper: natural Piper voices.
                visible: !!Backend.voiceDownloads
                label: qsTr("Voices")
                value: Backend.voiceAvailable && Speech.engine.indexOf("Piper") === 0 ? Speech.engine.replace(/^Piper \((.*)\)$/, "$1")
                                                                                       : qsTr("Download")
                onClicked: pageStack.push(Qt.resolvedUrl("VoicesPage.qml"))
            }
            Label {
                // Chum build without piper: how to get natural voices.
                visible: chumBuild && !Backend.voiceDownloads
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("For natural voices install piper and put a Piper voice (.onnx and .onnx.json) for your language in %1")
                      .arg(Speech.voiceDir)
            }
            TextSwitch {
                text: qsTr("Keep the screen on while navigating")
                checked: page.s.keepScreenOn
                onCheckedChanged: if (checked !== page.s.keepScreenOn) Backend.setSetting("keepScreenOn", checked)
            }
            TextSwitch {
                text: qsTr("Turn the map with the direction of travel")
                checked: page.s.autoRotate
                onCheckedChanged: if (checked !== page.s.autoRotate) Backend.setSetting("autoRotate", checked)
            }
        }
        VerticalScrollDecorator {}
    }
}
