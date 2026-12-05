# Weston 9: the last release whose desktop shell still offers wl_shell,
# which Qt 5.6's Wayland client (Sailfish's) needs; newer Weston has only
# xdg_wm_base and the client crashes on its first surface.
FROM ubuntu:22.04
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends weston >/dev/null \
    && rm -rf /var/lib/apt/lists/*
