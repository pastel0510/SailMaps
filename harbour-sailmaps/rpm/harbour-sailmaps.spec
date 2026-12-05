Name:       harbour-sailmaps
Summary:    Maps, search and turn-by-turn navigation with OpenStreetMap
Version:    0.1.0
Release:    1
Group:      Applications/Location
# SailMaps itself is MIT. The CoMaps core and the built-in voices are linked
# in only when their prebuilt parts are next to the sources (see %%build), and
# bring their own licences (Licences page; tools/voices/components.txt).
%define sailmaps_comaps %(test -e comaps-prebuilt/lib/librouting.a && echo 1 || echo 0)
%define sailmaps_voices %(test -e sherpa-prebuilt/lib/libsherpa-onnx-c-api.so && echo 1 || echo 0)
%if %{sailmaps_comaps}
%define cfg_comaps CONFIG+=comaps
%define lic_comaps AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND BSL-1.0 AND FTL AND Unicode-3.0 AND Zlib
%endif
%if %{sailmaps_voices}
%define cfg_voices CONFIG+=voices
%define lic_voices AND Apache-2.0 AND BSD-3-Clause AND MPL-2.0 AND GPL-3.0-or-later
%endif
License:    MIT %{?lic_comaps} %{?lic_voices}
URL:        https://github.com/pastel0510/SailMaps
Source0:    %{name}-%{version}.tar.bz2

# The voices build bundles sherpa-onnx and onnxruntime in
# %%{_datadir}/%%{name}/lib (Harbour's place for private libraries). Keep
# them out of the package's Provides and Requires: Harbour allows neither.
%define __provides_exclude_from ^%{_datadir}/.*$
%define __requires_exclude ^(libsherpa-onnx-c-api|libonnxruntime)\\.so.*$

# Do not change: altering Vendor breaks the SailfishOS update path.
Vendor:     meego

# Only names on Harbour's allowed_requires.conf (tools/check-harbour-requires.py).
# Nemo.KeepAlive (DisplayBlanking, KeepAlive) ships in libkeepalive.
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   qt5-qtpositioning
Requires:   qml(QtPositioning)
Requires:   libkeepalive

BuildRequires:  pkgconfig(sailfishapp) >= 1.0.2
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Network)
BuildRequires:  pkgconfig(Qt5DBus)
# Linked by the Chum and voices builds (Piper prompts play via QSoundEffect).
BuildRequires:  pkgconfig(Qt5Multimedia)
BuildRequires:  desktop-file-utils
BuildRequires:  qt5-qttools-linguist

# The %%description carries SailfishOS:Chum catalogue metadata behind
# %%if 0%%{?_chum}, so one spec serves Harbour and Chum.
%description
SailMaps is a map and navigation app for Sailfish OS in the spirit of CoMaps:
OpenStreetMap maps, place search, routes for car, bicycle and walking, and
turn-by-turn guidance with a live cover.

It is a native Silica application: it follows your ambience, and the cover
shows the next turn while you navigate. Maps, search and routing work offline
together with OSM Scout Server.

%if 0%{?_chum}
Title: SailMaps
Type: desktop-application
Categories:
 - Maps
 - Navigation
 - Utility
DeveloperName: SailMaps contributors
Custom:
  Repo: %{url}
PackagerName: SailMaps contributors
Url:
  Homepage: %{url}
  Bugtracker: %{url}/issues
%endif

%prep
%setup -q -n %{name}-%{version}

%build
# CoMaps' offline routing and search are linked in when a prebuilt core is
# next to the sources (tools/comaps/build-sfos.sh; CI unpacks it there).
# Likewise Piper voices, when sherpa-onnx is (tools/voices/fetch-sherpa.sh).
%qmake5 SAILMAPS_VERSION=%{version} %{?sailmaps_chum:CONFIG+=chum} \
    %{?cfg_comaps} %{?cfg_voices}
%make_build

%install
%qmake5_install
desktop-file-install --delete-original \
  --dir %{buildroot}%{_datadir}/applications \
  %{buildroot}%{_datadir}/applications/*.desktop
# qml/chum/ needs plugins Harbour does not allow (MapboxMap); only the Chum
# build ships it.
%if 0%{!?sailmaps_chum:1}
rm -rf %{buildroot}%{_datadir}/%{name}/qml/chum
%endif
# mb2 leaves the binary unstripped; rpmlint and Harbour's validator flag it.
%{__strip} %{buildroot}%{_bindir}/%{name}
# The voices build's private libraries come with symbols (the validator warns).
if [ -d %{buildroot}%{_datadir}/%{name}/lib ]; then
    %{__strip} --strip-unneeded %{buildroot}%{_datadir}/%{name}/lib/*.so
fi

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png
