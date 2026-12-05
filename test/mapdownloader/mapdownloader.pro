# src/comaps/mapdownloader.cpp against a local HTTP server. Needs no CoMaps
# libraries: the downloader is plain Qt.
TEMPLATE = app
TARGET = tst_mapdownloader
QT += core network testlib
CONFIG += c++11 console testcase
CONFIG -= app_bundle
DEFINES += QT_NO_CAST_FROM_ASCII QT_NO_CAST_TO_ASCII
QMAKE_CXXFLAGS += -Wall -Wextra -Werror
INCLUDEPATH += ../../harbour-sailmaps/src/comaps
SOURCES += tst_mapdownloader.cpp ../../harbour-sailmaps/src/comaps/mapdownloader.cpp
HEADERS += ../../harbour-sailmaps/src/comaps/mapdownloader.h
