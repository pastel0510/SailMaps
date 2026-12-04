pragma Singleton
import QtQuick 2.6

/*
 * Test-only observer for the BackgroundJob stub. Production code never sees
 * this: it exists so a test can assert that the wakelock contract
 * (every triggered() is followed by exactly one finished()) actually holds.
 */
QtObject {
    property int triggeredCount: 0
    property int finishedCount: 0
    function reset() { triggeredCount = 0; finishedCount = 0 }
}
