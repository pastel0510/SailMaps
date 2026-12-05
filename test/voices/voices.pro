# Piper voices: preparing a voice for sherpa-onnx, the voice downloader
# against a local HTTP server, and (with SHERPA_DIR, from
# tools/voices/fetch-sherpa.sh x86_64 DIR) the built-in engine speaking
# through Speech.
#
# SAILMAPS_REAL_PIPER=<dir with a Piper voice> also speaks with a real voice.
TEMPLATE = app
TARGET = tst_voices
QT += core network testlib multimedia
CONFIG += c++11 console testcase
CONFIG -= app_bundle
DEFINES += QT_NO_CAST_FROM_ASCII QT_NO_CAST_TO_ASCII
DEFINES += FIXTURES=\\\"$$PWD/fixtures\\\"
QMAKE_CXXFLAGS += -Wall -Wextra -Werror
APP = ../../harbour-sailmaps/src
INCLUDEPATH += $$APP
SOURCES += tst_voices.cpp $$APP/voices/pipervoice.cpp $$APP/voices/voicedownloader.cpp $$APP/speech.cpp
HEADERS += $$APP/voices/pipervoice.h $$APP/voices/voicedownloader.h $$APP/speech.h

isEmpty(SHERPA_DIR): SHERPA_DIR = $$(SHERPA_DIR)
!isEmpty(SHERPA_DIR) {
    DEFINES += SAILMAPS_VOICES ESPEAK_DATA=\\\"$$SHERPA_DIR/espeak-ng-data\\\"
    INCLUDEPATH += $$SHERPA_DIR/include
    SOURCES += $$APP/voices/sherpatts.cpp
    HEADERS += $$APP/voices/sherpatts.h
    LIBS += -L$$SHERPA_DIR/lib -lsherpa-onnx-c-api -Wl,-rpath,$$SHERPA_DIR/lib
}
