TEMPLATE = app
TARGET = pageload
QT += core gui qml quick network
CONFIG += c++11 console
CONFIG -= app_bundle
INCLUDEPATH += ../../harbour-sailmaps/src
SOURCES += pageload.cpp ../../harbour-sailmaps/src/networkfactory.cpp ../../harbour-sailmaps/src/speech.cpp
HEADERS += ../../harbour-sailmaps/src/networkfactory.h ../../harbour-sailmaps/src/speech.h
