KV ?= v6.18.71
KVER = $(firstword $(subst -, ,$(patsubst v%,%,$(KV))))

.PHONY: all build package clean distclean help

all: build package

build:
	KV=$(KV) JOBS=$$(nproc) ./build.sh

package:
	KVER=$(KVER) ./package.sh

clean:
	rm -rf linux stage wukongpi-6.18-kernel.tar.gz wukongpi-6.18-kernel.tar.gz.sha256

distclean: clean
	rm -f build.log

help:
	@echo "make build     - cross-build Linux $(KV) for the Wukong Pi"
	@echo "make package   - build the install tarball"
	@echo "make all       - build + package"
	@echo "make clean     - remove build outputs"
