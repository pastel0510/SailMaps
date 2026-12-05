# Unit test of src/speech.cpp, Chum variant (the Harbour variant has no
# engine at all; tst_backend covers that).
TEMPLATE = app
TARGET = tst_speech
QT += core testlib multimedia
CONFIG += c++11 console testcase
CONFIG -= app_bundle
DEFINES += SAILMAPS_CHUM QT_NO_CAST_FROM_ASCII QT_NO_CAST_TO_ASCII
QMAKE_CXXFLAGS += -Wall -Wextra -Werror
INCLUDEPATH += ../../harbour-sailmaps/src
SOURCES += tst_speech.cpp ../../harbour-sailmaps/src/speech.cpp
HEADERS += ../../harbour-sailmaps/src/speech.h
