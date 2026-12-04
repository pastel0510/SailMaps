.pragma library

/*
 * Instruction sentences for routers that return only structured maneuvers
 * (OSRM). Valhalla brings its own localised sentences and does not use this.
 *
 * The strings go through qsTr so they are translated with the rest of the
 * app (translations/*.ts); "%1" is the street name.
 */

function text(m) {
    var onto = !!m.street
    switch (m.type) {
    case "depart":
        return onto ? qsTr("Head out on %1").arg(m.street) : qsTr("Head out")
    case "arrive":
        return qsTr("You have arrived at your destination")
    case "waypoint":
        return qsTr("You have reached a waypoint")
    case "continue":
        return onto ? qsTr("Continue on %1").arg(m.street) : qsTr("Continue straight")
    case "slight-right":
        return onto ? qsTr("Bear right onto %1").arg(m.street) : qsTr("Bear right")
    case "right":
        return onto ? qsTr("Turn right onto %1").arg(m.street) : qsTr("Turn right")
    case "sharp-right":
        return onto ? qsTr("Turn sharp right onto %1").arg(m.street) : qsTr("Turn sharp right")
    case "slight-left":
        return onto ? qsTr("Bear left onto %1").arg(m.street) : qsTr("Bear left")
    case "left":
        return onto ? qsTr("Turn left onto %1").arg(m.street) : qsTr("Turn left")
    case "sharp-left":
        return onto ? qsTr("Turn sharp left onto %1").arg(m.street) : qsTr("Turn sharp left")
    case "uturn":
        return onto ? qsTr("Make a U-turn onto %1").arg(m.street) : qsTr("Make a U-turn")
    case "keep-right":
        return onto ? qsTr("Keep right towards %1").arg(m.street) : qsTr("Keep right")
    case "keep-left":
        return onto ? qsTr("Keep left towards %1").arg(m.street) : qsTr("Keep left")
    case "merge":
        return onto ? qsTr("Merge onto %1").arg(m.street) : qsTr("Merge")
    case "roundabout":
        if (m.exit > 0)
            return onto ? qsTr("At the roundabout, take exit %1 onto %2").arg(m.exit).arg(m.street)
                        : qsTr("At the roundabout, take exit %1").arg(m.exit)
        return qsTr("Enter the roundabout")
    case "roundabout-exit":
        return onto ? qsTr("Exit the roundabout onto %1").arg(m.street) : qsTr("Exit the roundabout")
    case "ferry":
        return qsTr("Take the ferry")
    default:
        return onto ? qsTr("Continue on %1").arg(m.street) : qsTr("Continue")
    }
}
