TEMPLATE = app
TARGET = silicarun
CONFIG += sailfishapp c++11
QT += network
INCLUDEPATH += ../../harbour-sailmaps/src
SOURCES += silicarun.cpp ../../harbour-sailmaps/src/networkfactory.cpp ../../harbour-sailmaps/src/speech.cpp
HEADERS += ../../harbour-sailmaps/src/networkfactory.h ../../harbour-sailmaps/src/speech.h
