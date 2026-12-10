IMAGE_NAME  := socktainer-dns
IMAGE_TAG   := embedded
TARBALL     := $(IMAGE_NAME).tar

# Container engine for local image builds: docker (default), podman, or container.
# Override with `make build ENGINE=podman`.
ENGINE ?= docker

# Platforms in the published OCI archive: one image index with an image per platform.
PLATFORMS ?= linux/arm64,linux/amd64
# Platform of the single image `make build` loads into the engine.
PLATFORM ?= linux/arm64

.PHONY: build tarball clean test bench

# Build the OCI image for $(PLATFORM) (works on macOS and Linux).
# No musl toolchain required on the host — compilation happens inside the builder image.
build:
ifeq ($(ENGINE),docker)
	docker buildx build \
		--platform $(PLATFORM) \
		--load \
		-t $(IMAGE_NAME):$(IMAGE_TAG) .
else
	$(ENGINE) build \
		--platform $(PLATFORM) \
		-t $(IMAGE_NAME):$(IMAGE_TAG) .
endif

# Export a gzipped OCI archive with an image index for $(PLATFORMS) (the artifact consumed
# by socktainer). A platform other than the build host's needs emulation (binfmt/QEMU).
tarball:
ifeq ($(ENGINE),docker)
	# `--output type=oci` writes a real OCI layout tarball in one command, so a
	# failed build aborts instead of leaving a truncated .gz.
	docker buildx build \
		--platform $(PLATFORMS) \
		--output type=oci,dest=$(TARBALL) \
		-t $(IMAGE_NAME):$(IMAGE_TAG) .
else
	# podman / buildah: build a manifest list, then push every image of it into an OCI
	# archive (mirrors the CI `buildah manifest push --all` flow). A list left by an
	# earlier run is replaced so it does not collect stale images.
	-$(ENGINE) manifest rm $(IMAGE_NAME):$(IMAGE_TAG) 2>/dev/null
	$(ENGINE) build \
		--platform $(PLATFORMS) \
		--manifest $(IMAGE_NAME):$(IMAGE_TAG) .
	$(ENGINE) manifest push --all $(IMAGE_NAME):$(IMAGE_TAG) oci-archive:$(TARBALL):$(IMAGE_NAME):$(IMAGE_TAG)
endif
	gzip -f $(TARBALL)
	@echo "Tarball: $(TARBALL).gz ($$(wc -c < $(TARBALL).gz | tr -d ' ') bytes)"

# Run unit tests (native platform — no Docker or musl required).
test:
	cargo test

# Run criterion benchmarks (native platform).
bench:
	cargo bench

clean:
	rm -f $(TARBALL).gz
