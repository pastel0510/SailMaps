# CoMaps' offline routing and search (CONFIG+=comaps), linked statically
# from a prebuilt directory made by tools/comaps/package.sh:
#
#   qmake CONFIG+=comaps COMAPS_DIR=/path/to/prebuilt
#
# Without COMAPS_DIR, ./comaps-prebuilt next to this file is used (CI unpacks
# it there). docs/05-comaps-offline.md has the details.

isEmpty(COMAPS_DIR): COMAPS_DIR = $$(COMAPS_DIR)
isEmpty(COMAPS_DIR): COMAPS_DIR = $$PWD/comaps-prebuilt
!exists($$COMAPS_DIR/lib/librouting.a): error("CONFIG+=comaps: no CoMaps libraries in $$COMAPS_DIR (see tools/comaps/)")

DEFINES += SAILMAPS_COMAPS
# The CoMaps commit the core was built from, for the Licences page.
DEFINES += SAILMAPS_COMAPS_COMMIT=\\\"$$first($$list($$cat($$COMAPS_DIR/VERSION)))\\\"
INCLUDEPATH += $$PWD/src/comaps
SOURCES += $$PWD/src/comaps/comapsengine.cpp $$PWD/src/comaps/mapdownloader.cpp
HEADERS += $$PWD/src/comaps/comapsengine.h $$PWD/src/comaps/comapscore.h $$PWD/src/comaps/mapdownloader.h

# comapscore.cpp is the one file that includes CoMaps headers. CoMaps needs
# C++23 while the rest of the app is C++11 against Qt 5.6, so it gets its
# own compile rule. defines.txt carries the flags the libraries were built
# with that change the ABI (-D_FILE_OFFSET_BITS=64 on armv7hl).
COMAPS_FLAGS = $$cat($$COMAPS_DIR/defines.txt)
COMAPS_INC = $$COMAPS_DIR/include
COMAPS_CORE_SOURCES = $$PWD/src/comaps/comapscore.cpp
comapscore.input = COMAPS_CORE_SOURCES
comapscore.output = ${QMAKE_VAR_OBJECTS_DIR}${QMAKE_FILE_BASE}.o
comapscore.dependency_type = TYPE_C
comapscore.variable_out = OBJECTS
comapscore.commands = $$QMAKE_CXX -c $(CXXFLAGS) -std=gnu++23 -Wno-error -w \
    -DRELEASE -DNDEBUG $$COMAPS_FLAGS \
    -I$$COMAPS_INC -I$$COMAPS_INC/libs -I$$COMAPS_INC/3party/utfcpp/source \
    -I$$COMAPS_INC/3party/protobuf/protobuf/src -I$$COMAPS_INC/3party/opening_hours \
    -I$$COMAPS_INC/3party/glm -I$$COMAPS_INC/build/3party/jansson/jansson/include \
    -isystem $$COMAPS_INC/3party/boost \
    ${QMAKE_FILE_IN} -o ${QMAKE_FILE_OUT}
QMAKE_EXTRA_COMPILERS += comapscore

# Every archive in one group: CoMaps' libraries depend on each other in
# cycles. Only zlib and libdl from the system, both on the Harbour list
# (ICU is inside the archives, its data file in data/).
#
# Except CoMaps' map renderer: drape (OpenGL ES) and the Vulkan wrapper.
# Search and routing never use it, but a drape object that happens to carry
# a copy of a standard-library function (std::string::_M_append) satisfied
# the app's reference to it, and the linker then took the renderer in whole:
# GL, Vulkan, FreeType, HarfBuzz and their static initialisers, run at every
# start, against the phone's GPU stack. The 0.1.34 release crashed on
# opening on a Jolla Phone with it. build.yml fails a build whose binary
# refers to GL or Vulkan again.
COMAPS_RENDERER = $$COMAPS_DIR/lib/libdrape.a $$COMAPS_DIR/lib/libvulkan_wrapper.a
LIBS += -Wl,--start-group $$files($$COMAPS_DIR/lib/*.a) -Wl,--end-group
LIBS -= $$COMAPS_RENDERER
# The app is linked with -rdynamic (sailfishapp), which would export every
# symbol of these archives too: their copies of FreeType, expat and the like
# could then stand in for the system's own in Qt and fontconfig. Keep the
# archives' symbols private (main stays exported for the launcher).
QMAKE_LFLAGS += -Wl,--exclude-libs,ALL
LIBS += -lz -ldl -lpthread

# The core's data files (about 8 MB).
comapsdata.files = $$COMAPS_DIR/data/*
comapsdata.path = /usr/share/$${TARGET}/comaps
INSTALLS += comapsdata
