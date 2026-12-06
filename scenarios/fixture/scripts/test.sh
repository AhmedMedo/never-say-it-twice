#!/bin/sh
# Runs the unit tests.
set -e
cd "$(dirname "$0")/.."
node --test
