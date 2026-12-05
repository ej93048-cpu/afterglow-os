# Afterglow OS — a Fedora Atomic (bootc) image built for gaming.
ARG BASE_IMAGE=ghcr.io/ublue-os/kinoite-main
ARG BASE_TAG=latest
ARG NVIDIA_AKMODS=ghcr.io/ublue-os/akmods-nvidia-open
ARG FEDORA_MAJOR=45

# Build scripts live in a throwaway stage so they don't end up in the final image.
FROM scratch AS ctx
COPY build_files /

# Prebuilt NVIDIA driver packages; only installed when VARIANT=nvidia.
FROM ${NVIDIA_AKMODS}:main-${FEDORA_MAJOR} AS nvidia

FROM ${BASE_IMAGE}:${BASE_TAG}
ARG OS_NAME="Afterglow OS"
ARG OS_VERSION=dev
ARG VARIANT=main
# Registry image this edition updates from (written to /usr/share/afterglow/image-info.json).
ARG IMAGE_REF=""
LABEL org.opencontainers.image.title="${OS_NAME}" \
      org.opencontainers.image.version="${OS_VERSION}"

# Config files, services and helper scripts shipped in the OS.
COPY system_files /

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=nvidia,source=/rpms,target=/nvidia-rpms \
    --mount=type=cache,dst=/var/cache \
    --mount=type=tmpfs,dst=/tmp \
    VARIANT=${VARIANT} IMAGE_REF=${IMAGE_REF} /ctx/build.sh

# Catch common mistakes that would make the image unbootable or un-updatable.
RUN bootc container lint
