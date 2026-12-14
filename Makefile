SIZE  ?= 20G
MEM  ?= 4G
DISK = disk.qcow2
ISO = $(shell ls -t vektor-release/*.iso 2>/dev/null | head -1)
OVMF_VARS ?= assets/ovmf_vars.fd

OVMF_CODE ?= $(firstword $(wildcard \
	/usr/share/edk2-ovmf/x64/OVMF_CODE.fd \
	/usr/share/edk2/ovmf/OVMF_CODE.fd \
	/usr/share/edk2/x64/OVMF_CODE.4m.fd \
	/usr/share/OVMF/OVMF_CODE_4M.fd \
	/usr/share/OVMF/OVMF_CODE.fd))

OVMF_VARS_SRC ?= $(firstword $(wildcard \
	/usr/share/edk2-ovmf/x64/OVMF_VARS.fd \
	/usr/share/edk2/ovmf/OVMF_VARS.fd \
	/usr/share/edk2/x64/OVMF_VARS.4m.fd \
	/usr/share/OVMF/OVMF_VARS_4M.fd \
	/usr/share/OVMF/OVMF_VARS.fd))

ZIG_FLAGS ?= -Doptimize=ReleaseSafe

.PHONY: test
test: build
	@[ -f "$(ISO)" ] || { echo "No ISO found (set ISO=path.iso)"; exit 1; }
	@[ -n "$(OVMF_CODE)" ] && [ -n "$(OVMF_VARS_SRC)" ] || { echo "OVMF not found (set OVMF_CODE and OVMF_VARS_SRC)"; exit 1; }
	@mkdir -p $(dir $(DISK)) $(dir $(OVMF_VARS))
	@[ -f "$(DISK)" ] || qemu-img create -f qcow2 "$(DISK)" $(SIZE)
	@[ -f "$(OVMF_VARS)" ] || cp "$(OVMF_VARS_SRC)" "$(OVMF_VARS)"
	@echo "Starting UEFI VM with ISO: $(ISO)"
	qemu-system-x86_64 \
		-enable-kvm -cpu host -machine q35,accel=kvm \
		-smp $$(nproc) -m $(MEM) \
		-drive file=$(DISK),format=qcow2,if=virtio \
		-drive if=pflash,format=raw,readonly=on,file=$(OVMF_CODE) \
		-drive if=pflash,format=raw,file=$(OVMF_VARS) \
		-drive file=$(ISO),media=cdrom,readonly=on,cache=none \
		-boot order=d,menu=on \
		-vga virtio -display gtk \
		-usb -device usb-tablet \
		-netdev user,id=net0,hostfwd=tcp::2222-:22 \
		-device virtio-net-pci,netdev=net0 \
		-virtfs local,path=$(CURDIR)/zig-out/bin,mount_tag=host,security_model=none

build:
	zig build $(ZIG_FLAGS)

.PHONY: install
install:
	install -Dm755 zig-out/bin/vektor /usr/bin/vektor

.PHONY: remove
remove:
	rm -fr	/usr/bin/vektor

.PHONY: clean
clean:
	rm -rf zig-out .zig-cache
