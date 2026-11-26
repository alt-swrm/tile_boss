#!/usr/bin/env bash
# Prints the build number: 10-minute steps since 2026-11-26 00:00 UTC, so
# every build gets a larger number than the last (one number per release
# run, shared by all its artifacts).
echo $(( ($(date -u +%s) / 60 - 29927520) / 10 ))
