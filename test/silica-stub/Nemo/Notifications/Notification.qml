import QtQuick 2.6
import Nemo.Notifications 1.0
QtObject {
    property string category
    property string appName
    property string summary
    property string body
    property string previewSummary
    property string previewBody
    property int replacesId: 0
    property bool isTransient: false
    property var remoteActions
    property int urgency: 1
    signal clicked()
    signal closed(int reason)
    function publish() {
        replacesId = 1
        NotificationProbe.published++
        NotificationProbe.last = summary + " / " + body
        NotificationProbe.lastActions = remoteActions || []
    }
    function close() {}
    // Same signature as nemo-qml-plugin-notifications' helper.
    function remoteAction(name, displayName, service, path, iface, method, args) {
        return { name: name, displayName: displayName, service: service, path: path,
                 iface: iface, method: method, arguments: args }
    }
}
