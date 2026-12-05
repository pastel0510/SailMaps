# The Licences page's model (src/licences.cpp) and the licence files the
# repository and the voices build must carry.
TEMPLATE = app
TARGET = tst_licences
QT += core gui testlib
CONFIG += c++11 console testcase
CONFIG -= app_bundle
DEFINES += QT_NO_CAST_FROM_ASCII QT_NO_CAST_TO_ASCII
DEFINES += ROOT_DIR=\\\"$$PWD/../..\\\"
QMAKE_CXXFLAGS += -Wall -Wextra -Werror
APP = ../../harbour-sailmaps/src
INCLUDEPATH += $$APP
SOURCES += tst_licences.cpp $$APP/licences.cpp
HEADERS += $$APP/licences.h
