# Piper voices inside the app (CONFIG+=voices), through sherpa-onnx's C API.
# The prebuilt directory is made by tools/voices/fetch-sherpa.sh:
#
#   qmake CONFIG+=voices SHERPA_DIR=/path/to/sherpa-prebuilt
#
# Without SHERPA_DIR, ./sherpa-prebuilt next to this file is used (CI puts it
# there). docs/06-voices.md has the details.
#
#   lib/libsherpa-onnx-c-api.so, lib/libonnxruntime.so -> /usr/share/<app>/lib
#   include/sherpa-onnx/c-api/c-api.h
#   espeak-ng-data/                                    -> /usr/share/<app>/espeak-ng-data
#   LICENSES/

isEmpty(SHERPA_DIR): SHERPA_DIR = $$(SHERPA_DIR)
isEmpty(SHERPA_DIR): SHERPA_DIR = $$PWD/sherpa-prebuilt
!exists($$SHERPA_DIR/lib/libsherpa-onnx-c-api.so): error("CONFIG+=voices: no sherpa-onnx in $$SHERPA_DIR (see tools/voices/)")

DEFINES += SAILMAPS_VOICES
# QSoundEffect plays the synthesised prompt (libQt5Multimedia: Harbour-allowed).
QT += multimedia
INCLUDEPATH += $$SHERPA_DIR/include
SOURCES += $$PWD/src/voices/sherpatts.cpp
HEADERS += $$PWD/src/voices/sherpatts.h

# Harbour lets an app bundle private libraries only under
# /usr/share/<name>/lib, found through the binary's RPATH.
LIBS += -L$$SHERPA_DIR/lib -lsherpa-onnx-c-api
QMAKE_LFLAGS += -Wl,-rpath,/usr/share/$${TARGET}/lib

voicelibs.path = /usr/share/$${TARGET}/lib
voicelibs.files = $$SHERPA_DIR/lib/libsherpa-onnx-c-api.so $$SHERPA_DIR/lib/libonnxruntime.so
espeakdata.path = /usr/share/$${TARGET}
espeakdata.files = $$SHERPA_DIR/espeak-ng-data
voicelicenses.path = /usr/share/$${TARGET}/licenses
voicelicenses.files = $$SHERPA_DIR/LICENSES/*
INSTALLS += voicelibs espeakdata voicelicenses
