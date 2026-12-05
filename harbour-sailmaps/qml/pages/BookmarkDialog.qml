/* BookmarkDialog — rename, recategorise or annotate a bookmark. */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api/Db.js" as Db

Dialog {
    id: dialog
    allowedOrientations: Orientation.All
    property var bookmark
    canAccept: name.text.trim().length > 0

    Column {
        width: parent.width
        DialogHeader { title: qsTr("Bookmark") }
        TextField {
            id: name
            width: parent.width
            label: qsTr("Name")
            placeholderText: label
            text: dialog.bookmark ? dialog.bookmark.name : ""
            EnterKey.iconSource: "image://theme/icon-m-enter-next"
            EnterKey.onClicked: category.focus = true
        }
        TextField {
            id: category
            width: parent.width
            label: qsTr("Category")
            placeholderText: label
            text: dialog.bookmark ? dialog.bookmark.category : ""
            EnterKey.iconSource: "image://theme/icon-m-enter-next"
            EnterKey.onClicked: note.focus = true
        }
        TextField {
            id: note
            width: parent.width
            label: qsTr("Note")
            placeholderText: label
            text: dialog.bookmark ? dialog.bookmark.note : ""
            EnterKey.iconSource: "image://theme/icon-m-enter-accept"
            EnterKey.onClicked: dialog.accept()
        }
    }
    onAccepted: Db.updateBookmark({ id: bookmark.id, name: name.text.trim(),
                                    category: category.text.trim(), note: note.text.trim() })
}
