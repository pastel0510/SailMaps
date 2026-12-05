# Spike shim: CoMaps' CMake hard-requires find_package(Qt6 ... Core Network) on Linux.
# Sailfish OS has Qt 5.6 only; map Qt6::<C> onto Qt5::<C> so the core libs configure.
find_package(Qt5 5.6 REQUIRED COMPONENTS ${Qt6_FIND_COMPONENTS})
foreach(_c IN LISTS Qt6_FIND_COMPONENTS)
  if (NOT TARGET Qt6::${_c})
    add_library(Qt6::${_c} INTERFACE IMPORTED)
    set_target_properties(Qt6::${_c} PROPERTIES INTERFACE_LINK_LIBRARIES Qt5::${_c})
  endif()
  set(Qt6${_c}_FOUND TRUE)
endforeach()
set(Qt6_VERSION 6.4.0)   # pass CoMaps' MINIMUM_REQUIRED_QT_VERSION check; real version is Qt5_VERSION
set(Qt6_FOUND TRUE)
