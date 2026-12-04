pragma Singleton
import QtQuick 2.6
// Test-only counter: how many notifications were published, and the last one.
QtObject {
    property int published: 0
    property string last: ""
    property var lastActions: []
    function reset() { published = 0; last = ""; lastActions = [] }
}
