# Compile-only check of the whole C++ layer, main() included, against a stub
# sailfishapp.h, with the device build's strictness. Both the Harbour and the
# Chum variant are built (run-tests.sh passes CONFIG+=chum the second time).
TEMPLATE = app
TARGET = compile-check
QT += core gui qml quick network dbus
CONFIG += c++11 console
CONFIG -= app_bundle
QMAKE_CXXFLAGS += -Wall -Wextra -Werror -Wno-deprecated-declarations
DEFINES += QT_NO_CAST_FROM_ASCII QT_NO_CAST_TO_ASCII
chum: DEFINES += SAILMAPS_CHUM
chum: QT += multimedia
INCLUDEPATH += stub ../../harbour-sailmaps/src
SOURCES += $$files(../../harbour-sailmaps/src/*.cpp) \
    ../../harbour-sailmaps/src/voices/pipervoice.cpp ../../harbour-sailmaps/src/voices/voicedownloader.cpp
HEADERS += $$files(../../harbour-sailmaps/src/*.h) \
    ../../harbour-sailmaps/src/voices/pipervoice.h ../../harbour-sailmaps/src/voices/voicedownloader.h
comaps: include(../../harbour-sailmaps/comaps.pri)
voices: include(../../harbour-sailmaps/voices.pri)
voices: QMAKE_LFLAGS += -Wl,-rpath,$$SHERPA_DIR/lib
