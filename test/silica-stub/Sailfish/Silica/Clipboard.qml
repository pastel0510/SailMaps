pragma Singleton
import QtQuick 2.6
// Stub of Silica's Clipboard singleton (`Clipboard.text`, attested).
QtObject { property string text; property bool hasText: text.length > 0 }
