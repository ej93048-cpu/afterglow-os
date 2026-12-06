# Afterglow OS build commands.
#   make image   build the OS container image   (add NVIDIA=1 for the NVIDIA edition)
#   make iso     turn it into a bootable installer ISO (output/, or output/nvidia/)
#   make rechunk split the built image into small layers (what GitHub publishes)
#   make release start the next version (YY.MM + codename)
#   make vm      boot the installer ISO in a QEMU virtual machine
#   make run     boot the installed test disk

conf = $(shell . build_files/os.conf && echo "$$$(1)")
rel  = $(shell . build_files/release.conf && echo "$$$(1)")
OS_ID      := $(call conf,OS_ID)
BASE_IMAGE := $(call conf,BASE_IMAGE)
BASE_TAG   := $(call conf,BASE_TAG)
FEDORA_MAJOR  := $(call conf,FEDORA_MAJOR)
NVIDIA_AKMODS := $(call conf,NVIDIA_AKMODS)
# Where installed PCs get updates from (GitHub Actions passes its own).
IMAGE_REGISTRY ?= $(call conf,IMAGE_REGISTRY)
OS_NAME    := $(call conf,OS_NAME)
RELEASE    := $(call rel,RELEASE)
CODENAME   := $(call rel,CODENAME)

# `make image NVIDIA=1` (and `make iso NVIDIA=1`) builds the NVIDIA edition.
ifeq ($(NVIDIA),1)
VARIANT := nvidia
IMAGE_NAME := $(OS_ID)-nvidia
OUT := output/nvidia
else
VARIANT := main
IMAGE_NAME := $(OS_ID)
OUT := output
endif
IMAGE := localhost/$(IMAGE_NAME):latest
DISK  := output/test-disk.qcow2
ISO   := $(OUT)/bootiso/install.iso   # make vm NVIDIA=1 tests the NVIDIA ISO

# Shared QEMU settings for the test VM.
QEMU := qemu-system-x86_64 \
	-enable-kvm -cpu host -smp 4 -m 8G \
	-machine q35 \
	-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
	-drive if=pflash,format=raw,file=output/OVMF_VARS.fd \
	-drive file=$(DISK),if=virtio \
	-device virtio-vga \
	-nic user,model=virtio-net-pci \
	-audiodev pipewire,id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0

# Display: use SPICE (shared clipboard, via spice-vdagent in the guest) when the
# SPICE viewer is installed (sudo apt install virt-viewer); otherwise plain GTK.
ifneq ($(shell command -v remote-viewer),)
DISPLAY_ARGS := -display spice-app \
	-device virtio-serial-pci \
	-chardev spicevmc,id=vdagent,name=vdagent \
	-device virtserialport,chardev=vdagent,name=com.redhat.spice.0
else
DISPLAY_ARGS := -display gtk
endif

.PHONY: image rechunk iso vm run art clean release

# Regenerate wallpaper + theme previews (uses Pillow inside the OS image).
art:
	podman run --rm -v "$(CURDIR)":/src:Z -w /src $(IMAGE) python3 scripts/make-art.py

image:
	podman build \
		--build-arg BASE_IMAGE=$(BASE_IMAGE) \
		--build-arg BASE_TAG=$(BASE_TAG) \
		--build-arg OS_NAME="$(OS_NAME)" \
		--build-arg OS_VERSION=$(RELEASE) \
		--build-arg VARIANT=$(VARIANT) \
		--build-arg FEDORA_MAJOR=$(FEDORA_MAJOR) \
		--build-arg NVIDIA_AKMODS=$(NVIDIA_AKMODS) \
		--build-arg IMAGE_REF=$(IMAGE_REGISTRY)/$(IMAGE_NAME):latest \
		-t $(IMAGE) -t localhost/$(IMAGE_NAME):$(RELEASE) .
	@echo 'Built $(OS_NAME) $(RELEASE) "$(CODENAME)" ($(VARIANT)) as $(IMAGE)'

# Split the built image into small per-package layers, as GitHub Actions does before
# publishing, so updates only download what changed. Needs root, like `make iso`.
# Result: localhost/<name>:chunked in root's podman storage.
rechunk:
	podman save $(IMAGE) | sudo podman load
	sudo scripts/rechunk.sh $(IMAGE) containers-storage:localhost/$(IMAGE_NAME):chunked \
		docker://$(IMAGE_REGISTRY)/$(IMAGE_NAME):latest

# Next version for every change pushed to GitHub; MAJOR=1 also moves to the next codename.
release:
	@scripts/bump-release.sh $(if $(filter 1,$(MAJOR)),major)

iso:
	mkdir -p $(OUT)
	# The ISO builder needs root, so copy the image into root's podman storage first.
	podman save $(IMAGE) | sudo podman load
	sudo podman run --rm -it --privileged --pull=newer \
		--security-opt label=type:unconfined_t \
		-v ./$(OUT):/output \
		-v /var/lib/containers/storage:/var/lib/containers/storage \
		quay.io/centos-bootc/bootc-image-builder:latest \
		--type anaconda-iso --rootfs btrfs \
		$(IMAGE)
	# Afterglow look for the installer + boot menu (see scripts/brand-iso.sh).
	sudo podman run --rm --security-opt label=disable \
		-v ./$(OUT):/output -v "$(CURDIR)":/src:ro \
		$(IMAGE) /src/scripts/brand-iso.sh /output/bootiso/install.iso

vm:
	@test -f $(ISO) || { echo "No ISO yet — run 'make iso' first"; exit 1; }
	@test -f $(DISK) || qemu-img create -f qcow2 $(DISK) 64G
	cp --update=none /usr/share/OVMF/OVMF_VARS_4M.fd output/OVMF_VARS.fd
	$(QEMU) $(DISPLAY_ARGS) -cdrom $(ISO) -boot menu=on

# Boot the already-installed test disk (no installer ISO attached).
run:
	@test -f $(DISK) || { echo "No test disk yet — run 'make vm' and install first"; exit 1; }
	@test -f output/OVMF_VARS.fd || cp /usr/share/OVMF/OVMF_VARS_4M.fd output/OVMF_VARS.fd
	$(QEMU) $(DISPLAY_ARGS)

clean:
	sudo rm -rf output
