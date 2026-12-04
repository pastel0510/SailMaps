import QtQuick 2.6
import Nemo.KeepAlive 1.2
QtObject {
    // Values mirror nemo-keepalive's BackgroundActivity::Frequency.
    enum Frequency {
        Range = 0, ThirtySeconds = 30, TwoAndHalfMinutes = 150,
        FiveMinutes = 300, TenMinutes = 600, FifteenMinutes = 900,
        ThirtyMinutes = 1800, OneHour = 3600, TwoHours = 7200,
        FourHours = 14400, EightHours = 28800, TenHours = 36000,
        TwelveHours = 43200, TwentyFourHours = 86400
    }
    property int frequency: 300
    property bool enabled: false
    property bool running: false
    property bool triggeredOnEnable: false
    property int minimumWait: 0
    property int maximumWait: 0
    signal triggered()
    function finished() { running = false; Probe.finishedCount++ }
    function begin() { running = true }
    // Test hook: fire the job as the real one would on a heartbeat wakeup.
    function fire() { Probe.triggeredCount++; running = true; triggered() }
}
