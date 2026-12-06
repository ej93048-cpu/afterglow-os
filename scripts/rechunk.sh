#!/usr/bin/bash
# Split a built Afterglow OS image into many small layers, grouped by package, so an
# installed PC only downloads what changed in an update instead of the whole image.
#
#   sudo scripts/rechunk.sh IMAGE OUTPUT [PREVIOUS]
#
#   IMAGE     the built image in root's podman storage, e.g. localhost/afterglow-nvidia:latest
#             (copy a rootless build there first: podman save IMAGE | sudo podman load)
#   OUTPUT    where the split image goes, in TRANSPORT:TARGET form, e.g.
#             containers-storage:localhost/afterglow-nvidia:chunked  or  oci:/mnt/out/afterglow:latest
#   PREVIOUS  (optional) the last published image, e.g.
#             docker://ghcr.io/owner/afterglow-nvidia:latest
#             The new image keeps the same split as that one, so packages that didn't change
#             keep exactly the same layers and aren't downloaded again. Ignored when it can't
#             be read or wasn't split by this script (the first run starts a fresh split).
#
# Uses rpm-ostree from inside the image itself, so nothing extra is needed on the build
# machine besides podman and skopeo. Needs root: rpm-ostree starts its own podman to read
# the image, and that only works reliably when the outer podman is rootful.
#
# Set RECHUNK_TMP to a folder on a big disk for rpm-ostree's working files (several GB).
set -euo pipefail
IMAGE="$1"; OUTPUT="$2"; PREVIOUS="${3:-}"
MAX_LAYERS=96          # podman 5 / bootc handle this fine; more layers = finer updates

say() { printf '==> %s\n' "$*"; }

if [ "$(id -u)" != 0 ]; then
    echo "rechunk.sh needs root (run it with sudo)" >&2
    exit 1
fi

args=(--bootc --format-version=1 --max-layers "$MAX_LAYERS" --from "$IMAGE")
previous=()
if [ -n "$PREVIOUS" ]; then
    # Only a previous image split by rpm-ostree carries its layer plan (the
    # "ostree.components" annotation on each layer).
    if skopeo inspect --raw "$PREVIOUS" 2>/dev/null | grep -q '"ostree.components"'; then
        say "Keeping the layer split of $PREVIOUS"
        previous=(--previous-build "$PREVIOUS")
    else
        say "No earlier split image at $PREVIOUS: starting a fresh split"
    fi
fi

# rpm-ostree reads root's podman store directly, so share it at the same path.
mounts=(-v /var/lib/containers:/var/lib/containers)
if [ -n "${RECHUNK_TMP:-}" ]; then
    mkdir -p "$RECHUNK_TMP"
    mounts+=(-v "$RECHUNK_TMP:/var/tmp")
fi
dir=""
# rpm-ostree writes into an existing OCI layout: start with an empty one.
fresh_layout() {
    rm -rf "${dir:?}"/*
    mkdir -p "$dir"
    echo '{"imageLayoutVersion": "1.0.0"}' > "$dir/oci-layout"
    echo '{"schemaVersion": 2, "manifests": []}' > "$dir/index.json"
}
case "$OUTPUT" in
    oci:*)
        dir="${OUTPUT#oci:}"; tag=""
        case "$dir" in *:*) tag=":${dir#*:}"; dir="${dir%%:*}" ;; esac
        mkdir -p "$dir"
        [ -f "$dir/index.json" ] || fresh_layout
        # Mounted at a fixed path: inside the image /mnt (and /var/mnt) don't exist.
        mounts+=(-v "$dir:/rechunk-out")
        args+=(--output "oci:/rechunk-out$tag")
        ;;
    *)
        args+=(--output "$OUTPUT")
        ;;
esac

split() {
    podman run --rm --privileged --security-opt label=disable --pull=never "${mounts[@]}" \
        --entrypoint /usr/bin/rpm-ostree "$IMAGE" compose build-chunked-oci "${args[@]}" "$@"
}

say "Splitting $IMAGE into up to $MAX_LAYERS layers"
if ! split "${previous[@]}"; then
    # Keeping the old split can fail when the image changed a lot (rpm-ostree 2026.3
    # panics in its chunking code, e.g. when a release adds whole new apps). A fresh
    # split still works; installed PCs just download the whole image once.
    [ ${#previous[@]} -gt 0 ] || exit 1
    say "Couldn't keep the earlier split: starting a fresh one"
    [ -z "$dir" ] || fresh_layout
    split
fi
say "Done: $OUTPUT"
