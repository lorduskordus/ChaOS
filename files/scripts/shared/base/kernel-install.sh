#!/usr/bin/env bash

# Installs a specified kernel and NVIDIA drivers if needed

set -euo pipefail

setup-sbkey () {
    curl -fLs --create-dirs \
    "https://raw.githubusercontent.com/ublue-os/akmods/refs/heads/main/certs/public_key.der" \
    -o /etc/pki/akmods/certs/akmods-ublue.der

    JUSTFILE_DIR="${CONFIG_DIRECTORY}/justfiles/shared/base"
    if [ ! -d "${JUSTFILE_DIR}" ]; then
        echo "Error: The directory '${JUSTFILE_DIR}' does not exist."
        exit 1
    fi

    cat <<'EOF' > "${JUSTFILE_DIR}/90-ublue-sbkey.just"
# Enroll Nvidia driver & KMOD signing key for secure boot - Enter password "universalblue" if prompted
enroll-secure-boot-key:
    #!/usr/bin/bash
    ENROLLMENT_PASSWORD="universalblue"
    SECUREBOOT_KEY=/etc/pki/akmods/certs/akmods-ublue.der
    sudo mokutil --timeout -1
    echo -e "$ENROLLMENT_PASSWORD\n$ENROLLMENT_PASSWORD" | sudo mokutil --import "$SECUREBOOT_KEY"
    echo -e 'At next reboot, the mokutil UEFI menu UI will be displayed (*QWERTY* keyboard input and navigation).\nThen, select "Enroll MOK", and input "universalblue" as the password'
EOF
}

get-akmods () {
    skopeo copy --retry-times 3 docker://ghcr.io/ublue-os/"${AKMODS_TYPE}":"${AKMODS_FLAVOR}"-"$(rpm -E %fedora)" dir:/tmp/akmods-rpms
    AKMODS_TARGZ=$(jq -r '.layers[].digest' </tmp/akmods-rpms/manifest.json | cut -d : -f 2)
    tar -xvzf /tmp/akmods-rpms/"$AKMODS_TARGZ" -C /tmp/
    mv /tmp/rpms/* /tmp/akmods-rpms/
    # NOTE: kernel-rpms should auto-extract into correct location
}

cleanup () {
    rm -rf /tmp/akmods-rpms
    rm -rf /tmp/kernel-rpms
    rm -rf /tmp/rpms
}

install-kernel () {
    echo "- Replacing kernel"

    get-akmods

    dnf5 -y remove kernel-{core,modules,modules-core,modules-extra,tools,tools-libs}

    dnf5 -y install \
      /tmp/kernel-rpms/kernel-[0-9]*.rpm \
      /tmp/kernel-rpms/kernel-core-*.rpm \
      /tmp/kernel-rpms/kernel-modules-*.rpm

    dnf5 versionlock add kernel kernel-core kernel-modules kernel-modules-core kernel-modules-extra
}

install-nvidia-drivers () {
    echo "- Installing NVIDIA drivers"

    export IMAGE_NAME=$(awk -F'/' '{print $3}' <<< "${BASE_IMAGE}" | cut -d'-' -f1)

    # curl -fLs "https://raw.githubusercontent.com/ublue-os/main/refs/heads/main/build_files/nvidia-install.sh" | bash

    NVIDIA_INSTALL="/tmp/akmods-rpms/ublue-os/nvidia-install.sh"
    if [ ! -f "${NVIDIA_INSTALL}" ]; then
        get-akmods
    fi

    ${NVIDIA_INSTALL}
}

build-initramfs () {
    echo "- Building initramfs"
    curl -fLs "https://raw.githubusercontent.com/ublue-os/main/refs/heads/main/build_files/initramfs.sh" | bash
}

install () {
    AKMODS_FLAVOR=${1:-"main"}

    INFO_STRING="Installing kernel (${AKMODS_FLAVOR})"

    case "${IMAGE_NAME}" in
        *nvidia-closed*)
            INFO_STRING+=" and NVIDIA drivers (closed)"
            AKMODS_TYPE="akmods-nvidia"
            NEEDS_NVIDIA=1
            ;;
        *nvidia*)
            INFO_STRING+=" and NVIDIA drivers (open)"
            AKMODS_TYPE="akmods-nvidia-open"
            NEEDS_NVIDIA=1
            ;;
        *)
            AKMODS_TYPE="akmods"
            NEEDS_NVIDIA=0
            ;;
    esac

    echo "${INFO_STRING}"

    install-kernel

    if (( NEEDS_NVIDIA )); then
        install-nvidia-drivers
    fi

    build-initramfs

    setup-sbkey

    cleanup
}

install "coreos-stable"
