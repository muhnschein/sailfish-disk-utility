#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
set -- dbus-daemon pkg-config \
    qtbase5-dev qtdeclarative5-dev qttools5-dev-tools \
    qml-module-qtquick2 qml-module-qtqml-models2
if [ "${GITHUB_ACTIONS:-}" = true ]; then
    DEBIAN_FRONTEND=noninteractive "$(dirname "$0")/apt-install.sh" --no-install-recommends "$@"
else
    sudo apt-get update -q
    sudo apt-get install -y -q --no-install-recommends "$@"
fi
rustup show active-toolchain || rustup toolchain install
