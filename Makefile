# SPDX-License-Identifier: AGPL-3.0-only
PREFIX ?= /usr/local
CFLAGS ?= -O2

all: lc-guest

.PHONY: all test smoke install-client install-guest clean

lc-guest: lc-guest.c
	$(CC) $(CFLAGS) -std=c99 -Wall -Wextra -o $@ lc-guest.c

test: lc-guest
	python3 tests/test.py

# Exercise the installed client against the configured guest.
smoke:
	sh tests/smoke.sh

install-client:
	install -d $(DESTDIR)$(PREFIX)/bin
	install -m 755 lc $(DESTDIR)$(PREFIX)/bin/lc

install-guest: lc-guest
	install -d $(DESTDIR)$(PREFIX)/libexec
	install -m 755 lc-guest $(DESTDIR)$(PREFIX)/libexec/lc-guest

clean:
	rm -f lc-guest
