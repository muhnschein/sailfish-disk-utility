#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
DEBIAN_FRONTEND=noninteractive "$(dirname "$0")/apt-install.sh" --no-install-recommends \
    dbus-daemon pkg-config \
    qtbase5-dev qtdeclarative5-dev qttools5-dev-tools \
    qml-module-qtquick2 qml-module-qtqml-models2
rustup show active-toolchain || rustup toolchain install
