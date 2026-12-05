/* MenuPage — everything that is not the map. */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"

Page {
    allowedOrientations: Orientation.All
    SilicaListView {
        anchors.fill: parent
        header: PageHeader { title: "SailMaps" }
        model: [
            { title: qsTr("Bookmarks"), icon: "image://theme/icon-m-favorite", page: "BookmarksPage.qml" }
        ].concat(Backend.comaps ? [
            { title: qsTr("Offline maps"), icon: "image://theme/icon-m-cloud-download", page: "OfflineMapsPage.qml" }
        ] : []).concat([
            { title: qsTr("Settings"), icon: "image://theme/icon-m-developer-mode", page: "SettingsPage.qml" },
            { title: qsTr("About"), icon: "image://theme/icon-m-about", page: "AboutPage.qml" }
        ])
        delegate: ListItem {
            contentHeight: Theme.itemSizeSmall
            Image {
                id: icon
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                source: modelData.icon + (highlighted ? "?" + Theme.highlightColor : "")
            }
            Label {
                anchors { left: icon.right; leftMargin: Theme.paddingLarge; verticalCenter: parent.verticalCenter }
                text: modelData.title
                color: highlighted ? Theme.highlightColor : Theme.primaryColor
            }
            onClicked: pageStack.push(Qt.resolvedUrl(modelData.page))
        }
    }
}
