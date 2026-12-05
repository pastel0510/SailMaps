# The CoMaps engine (src/comaps/) against CoMaps' own test map,
# data/minsk-pass.mwm. Needs a prebuilt CoMaps core for the host:
#   tools/comaps/build-host.sh <workdir>     (about 3 minutes on 4 cores)
#   COMAPS_DIR=<workdir>/prebuilt ./test/run-tests.sh
TEMPLATE = app
TARGET = tst_comaps
QT += core network testlib
CONFIG += c++11 console testcase
CONFIG -= app_bundle
DEFINES += QT_NO_CAST_FROM_ASCII QT_NO_CAST_TO_ASCII
QMAKE_CXXFLAGS += -Wall -Wextra -Werror
SOURCES += tst_comaps.cpp
include(../../harbour-sailmaps/comaps.pri)
