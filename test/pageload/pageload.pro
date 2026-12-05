TEMPLATE = app
TARGET = pageload
QT += core gui qml quick network
CONFIG += c++11 console
CONFIG -= app_bundle
INCLUDEPATH += ../../harbour-sailmaps/src
SOURCES += pageload.cpp ../../harbour-sailmaps/src/networkfactory.cpp ../../harbour-sailmaps/src/speech.cpp \
    ../../harbour-sailmaps/src/voices/voicedownloader.cpp ../../harbour-sailmaps/src/voices/pipervoice.cpp \
    ../../harbour-sailmaps/src/licences.cpp
HEADERS += ../../harbour-sailmaps/src/networkfactory.h ../../harbour-sailmaps/src/speech.h \
    ../../harbour-sailmaps/src/licences.h \
    ../../harbour-sailmaps/src/voices/voicedownloader.h
DEFINES += APP_DIR=\\\"$$PWD/../../harbour-sailmaps\\\"
