# Makefile - Build the tcp_mycc kernel module
#
# Usage:
#   make - build the module against the running kernel
#   make clean - remove build artifacts
#   make install - install into /lib/modules/$(KVER)/extra/
#   make uninstall - remove installed module

KVER   ?= $(shell uname -r)
KDIR   ?= /lib/modules/$(KVER)/build
PWD    := $(shell pwd)

obj-m  := tcp_mycc.o

tcp_mycc-objs := src/tcp_mycc.o
ccflags-y     += -I$(PWD)/include -I$(PWD)/src

.PHONY: all clean install uninstall load unload

all:
	$(MAKE) -C $(KDIR) M=$(PWD) modules

clean:
	$(MAKE) -C $(KDIR) M=$(PWD) clean

install: all
	$(MAKE) -C $(KDIR) M=$(PWD) modules_install
	depmod -a

uninstall:
	rm -f /lib/modules/$(KVER)/extra/tcp_mycc.ko
	depmod -a

load: all
	@if lsmod | grep -q tcp_mycc; then \
		echo "tcp_mycc already loaded"; \
	else \
		insmod tcp_mycc.ko && echo "tcp_mycc loaded"; \
	fi

unload:
	@if lsmod | grep -q tcp_mycc; then \
		rmmod tcp_mycc && echo "tcp_mycc unloaded"; \
	else \
		echo "tcp_mycc is not loaded"; \
	fi
