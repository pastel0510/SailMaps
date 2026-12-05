# SailMaps — native Sailfish OS maps and navigation
#
# CONFIG += sailfishapp pulls in libsailfishapp and libmdeclarativecache5
# (the Silica booster), and enables the SAILFISHAPP_ICONS install rules.

TARGET = harbour-sailmaps

CONFIG += sailfishapp c++11
QT += network dbus

# Harbour forbids Qt private API; keep string conversions explicit too.
DEFINES += QT_NO_CAST_FROM_ASCII QT_NO_CAST_TO_ASCII
# The version the RPM is built as (the spec passes its Version).
!isEmpty(SAILMAPS_VERSION): DEFINES += SAILMAPS_VERSION=\\\"$$SAILMAPS_VERSION\\\"

# `CONFIG+=chum` for a SailfishOS:Chum build: voice prompts through
# espeak-ng (src/speech.cpp). The Harbour build must be made WITHOUT it.
chum {
    DEFINES += SAILMAPS_CHUM
    # QSoundEffect plays Piper's WAV output.
    QT += multimedia
}

# `CONFIG+=comaps` links CoMaps' routing and search core for offline maps
# (src/comaps/, comaps.pri). Allowed in both the Harbour and Chum builds.
comaps {
    include(comaps.pri)
}

# `CONFIG+=voices` runs Piper voices inside the app through sherpa-onnx
# (src/voices/, voices.pri). Allowed in both builds; aarch64 only for now.
voices {
    include(voices.pri)
}

# No `CONFIG += link_pkgconfig` here: it breaks sailfishapp.prf's linking
# (NzbSail docs/09, "What the first real SDK build found").

SOURCES += \
    src/harbour-sailmaps.cpp \
    src/dbusservice.cpp \
    src/licences.cpp \
    src/networkfactory.cpp \
    src/speech.cpp \
    src/voices/pipervoice.cpp \
    src/voices/voicedownloader.cpp

HEADERS += \
    src/appinfo.h \
    src/dbusservice.h \
    src/licences.h \
    src/networkfactory.h \
    src/speech.h \
    src/voices/pipervoice.h \
    src/voices/voicedownloader.h

DISTFILES += \
    harbour-sailmaps.desktop \
    rpm/harbour-sailmaps.spec \
    rpm/harbour-sailmaps.changes \
    $$files(qml/*.qml, true) \
    $$files(qml/*.js, true) \
    qml/api/qmldir \
    comaps.pri \
    voices.pri \
    qml/api/Providers.md

# SailMaps' own licence; the Licences page shows it with those of what the
# build links in (comaps.pri, voices.pri).
licence.files = LICENSE
licence.path = /usr/share/$${TARGET}
INSTALLS += licence

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172 256x256

CONFIG += sailfishapp_i18n
TRANSLATIONS += translations/harbour-sailmaps-fi.ts
