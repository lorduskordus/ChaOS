#!/usr/bin/env bash

# Installs all core stuff

set -euo pipefail

# Get stuff
prepare () {
    # Download Universal Blue packages config zip
    get-ublue-packages () {
        echo -e "\033[90mDownloading Universal Blue packages config zip file\033[0m"
        curl -fLs --create-dirs \
            https://github.com/ublue-os/packages/archive/refs/heads/main.zip \
            -o /tmp/ublue-config/packages.zip

        echo -e "\033[90mUnzipping the file\033[0m"
        unzip -q /tmp/ublue-config/packages.zip -d /tmp/ublue-config/
        rm /tmp/ublue-config/packages.zip
    }

    get-ublue-packages
}

# Remove no longer needed stuff
cleanup () {
    # Remove Universal Blue packages config dir
    remove-ublue-packages () {
        rm -r /tmp/ublue-config/
    }

    remove-ublue-packages
}

# Install ublue's ujust dependencies
install-ublue-just-deps () {
    cp /tmp/ublue-config/packages-main/packages/ublue-os-just/src/ugum /usr/bin/ugum
    chmod 755 /usr/bin/ugum

    mkdir -p /usr/lib/ujust/
    cp /tmp/ublue-config/packages-main/packages/ublue-os-just/src/lib-ujust/* /usr/lib/ujust/
}

install-ublue-just-distrobox () {
    JUSTFILE_DIR="/usr/share/bluebuild/justfiles/shared/base"
    mkdir -p "${JUSTFILE_DIR}"

    cat <<'EOF' >> "${JUSTFILE_DIR}/99-ublue-things.just"
# Create distroboxes from a defined manifest
distrobox-assemble CONTAINER="prompt" ACTION="create" FILE="/etc/distrobox/distrobox.ini":
    #!/usr/bin/bash
    # Distroboxes are gathered from distrobox.ini, please add them there
    source /usr/lib/ujust/ujust.sh
    AssembleList {{ FILE }} {{ ACTION }} {{ CONTAINER }}

EOF
}

# Install ublue's LUKS stuff
install-ublue-luks () {
    cp /tmp/ublue-config/packages-main/packages/ublue-os-luks/src/90-ublue-luks.conf /usr/lib/dracut/dracut.conf.d/

    cp /tmp/ublue-config/packages-main/packages/ublue-os-luks/src/luks* /usr/libexec/
    chmod 755 /usr/libexec/luks*

    JUSTFILE_DIR="/usr/share/bluebuild/justfiles/shared/base"
    mkdir -p "${JUSTFILE_DIR}"

    cat <<'EOF' >> "${JUSTFILE_DIR}/99-ublue-things.just"
# Enable automatic LUKS unlock via TPM
setup-luks-tpm-unlock:
    #!/usr/bin/bash
    sudo /usr/libexec/luks-enable-tpm2-autounlock

# Disable automatic LUKS unlock via TPM
remove-luks-tpm-unlock:
    #!/usr/bin/bash
    sudo /usr/libexec/luks-disable-tpm2-autounlock

EOF
}

# Install ublue's media automount
install-ublue-media-automount () {
    cp /tmp/ublue-config/packages-main/packages/ublue-os-media-automount-udev/ublue-os-media-automount.py /usr/libexec/
    chmod 755 /usr/libexec/ublue-os-media-automount.py

    cp /tmp/ublue-config/packages-main/packages/ublue-os-media-automount-udev/ublue-os-media-automount.service /usr/lib/systemd/system/
    cp /tmp/ublue-config/packages-main/packages/ublue-os-media-automount-udev/ublue-os-media-automount.conf /usr/lib/tmpfiles.d/
}

# Use ZSTD compression for initramfs
use-zstd-compression () {
    echo 'compress="zstd"' > /usr/lib/dracut/dracut.conf.d/10-compression.conf
}

# Install various udev rules
install-udev-rules () {
    # Universal Blue udev rules
    install-ublue-udev-rules () {
        echo -e "\033[90mCopying udev rules from Universal Blue\033[0m"
        cp /tmp/ublue-config/packages-main/packages/ublue-os-udev-rules/src/udev-rules.d/*.rules \
            /usr/lib/udev/rules.d/
    }

    # Game-device-udev rules
    install-game-device-rules () {
        echo -e "\033[90mDownloading game-device-udev zip file\033[0m"
        curl -fLs --create-dirs \
            https://codeberg.org/fabiscafe/game-devices-udev/archive/main.zip \
            -o /tmp/game-devices-udev/main.zip

        echo -e "\033[90mUnzipping the file\033[0m"
        unzip -q /tmp/game-devices-udev/main.zip \
            -d /tmp/game-devices-udev/

        rm /tmp/game-devices-udev/main.zip

        echo -e "\033[90mCopying udev rules from Game-device-udev\033[0m"
        find /tmp/game-devices-udev \
            -type f \
            -name '*.rules' \
            -exec cp {} /usr/lib/udev/rules.d/ \;

        echo -e "\033[90mPutting uinput to be loaded as a module in modules-load.d\033[0m"
        echo "uinput" > /usr/lib/modules-load.d/uinput.conf
    }

    # Install Oversteer udev rules
    install-oversteer-rules () {
        echo -e "\033[90mDownloading Oversteer udev zip file\033[0m"
        curl -fLs --create-dirs \
            https://github.com/berarma/oversteer/archive/refs/heads/master.zip \
            -o /tmp/oversteer-udev/master.zip

        echo -e "\033[90mUnzipping Oversteer udev zip file\033[0m"
        unzip -q /tmp/oversteer-udev/master.zip -d /tmp/oversteer-udev/
        rm /tmp/oversteer-udev/master.zip

        echo -e "\033[90mCopying Oversteer udev rules\033[0m"
        cp /tmp/oversteer-udev/oversteer-master/data/udev/*.rules \
            /usr/lib/udev/rules.d/

        rm -r /tmp/oversteer-udev/
    }

    # Android udev rule
    install-android-rules () {
        echo -e "\033[90mDownloading Android udev rule\033[0m"
        curl -fLs --create-dirs \
            https://raw.githubusercontent.com/M0Rf30/android-udev-rules/refs/heads/main/51-android.rules \
            -o /usr/lib/udev/rules.d/51-android.rules

        echo -e "\033[90mAdding adbusers group to sysusers.d\033[0m"
        echo "g adbusers - -" > /usr/lib/sysusers.d/android-udev.conf
    }

}

# Replaces installed free codecs with non-free ones
swap-non-free-codecs () {
    dnf5 -y swap \
        --from-repo fedora-multimedia \
        ffmpeg-free \
        ffmpeg

    dnf5 -y swap \
        --from-repo fedora-multimedia \
        libfdk-aac-free \
        libfdk-aac

    dnf5 -y swap \
        --from-repo fedora-multimedia \
        libavcodec-free \
        libavcodec

    dnf5 -y \
        --setopt=install_weak_deps=True \
        install \
        --repoid=fedora-multimedia \
        ffmpeg-libs
}

# Replace Fedora packages with Negativos (Mesa & HEIF)
replace-fedora-negativo () {
    dnf5 config-manager addrepo --from-repofile=https://negativo17.org/repos/fedora-multimedia.repo

    PKGS_INSTALL=(
        libva
        libva-intel-media-driver
        intel-gmmlib
        intel-mediasdk
        mesa-dri-drivers
        mesa-filesystem
        mesa-libEGL
        mesa-libGL
        mesa-libgbm
        mesa-va-drivers
        mesa-vulkan-drivers
    )

    dnf5 -y \
        --setopt=install_weak_deps=True \
        distro-sync \
        --repo fedora-multimedia \
        "${PKGS_INSTALL[@]}"
}

# Install core packages
install-core-packages () {
    PKGS_UBLUE_INSTALL=(
        alsa-firmware
        apr
        apr-util
        distrobox
        fdk-aac
        ffmpeg
        ffmpeg-libs
        ffmpegthumbnailer
        flatpak-spawn
        fuse
        fzf
        google-noto-sans-balinese-fonts
        google-noto-sans-cjk-fonts
        google-noto-sans-egyptian-hieroglyphs-fonts
        google-noto-sans-javanese-fonts
        google-noto-sans-sundanese-fonts
        grub2-tools-extra
        heif-pixbuf-loader
        htop
        intel-vaapi-driver
        just
        libavcodec
        libcamera
        libcamera-gstreamer
        libcamera-ipa
        libheif
        libcamera-tools
        libfdk-aac
        libimobiledevice-utils
        libratbag-ratbagd
        libva-utils
        lshw
        net-tools
        nvme-cli
        nvtop
        openrgb-udev-rules
        openssl
        pam-u2f
        pam_yubico
        pamu2fcfg
        pipewire-libs-extra
        pipewire-plugin-libcamera
        powerstat
        smartmontools
        solaar-udev
        speech-dispatcher-utils
        squashfs-tools
        symlinks
        tcpdump
        tmux
        traceroute
        usbmuxd
        wireguard-tools
        wl-clipboard
        xhost
        xorg-x11-xauth
        yubikey-manager
        zstd
    )

    PKGS_INSTALL=(
        rsms-inter-fonts
        adw-gtk3-theme
        davfs2
        ddcutil
        nm-connection-editor-desktop
        micro
        fish
        bat
        eza
    )

    PKGS_REMOVE=(
        firefox
        firefox-langpacks
        fedora-third-party
        fedora-flathub-remote
        fedora-workstation-repositories
    )

    dnf5 -y remove \
        --no-autoremove \
        "${PKGS_REMOVE[@]}"

    dnf5 -y \
        --setopt=install_weak_deps=True \
        install \
        "${PKGS_UBLUE_INSTALL[@]}" \
        "${PKGS_INSTALL[@]}"
}

# Helper function to bring everything together
install () {
    prepare

    replace-fedora-negativo
    swap-non-free-codecs
    install-core-packages

    install-ublue-just-deps
    install-ublue-just-distrobox
    install-ublue-luks
    install-ublue-media-automount
    use-zstd-compression
    install-udev-rules

    cleanup
}

install
