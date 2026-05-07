#!/bin/sh
nft delete table inet tor_vm 2>/dev/null || true
exit 0
