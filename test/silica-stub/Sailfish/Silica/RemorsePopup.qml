import QtQuick 2.6
Item {
    property string text
    property bool active: false
    signal triggered(); signal canceled()
    function execute(t, cb, timeout) { if (cb) cb() }
    function cancel() {}
}
