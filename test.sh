#!/bin/sh
# Runs the tests with the command line tools alone, which need telling where the Testing framework is.
set -e
cd "$(dirname "$0")"
developer=/Library/Developer/CommandLineTools/Library/Developer
swift test -Xswiftc -F -Xswiftc "$developer/Frameworks" \
    -Xlinker -F -Xlinker "$developer/Frameworks" \
    -Xlinker -rpath -Xlinker "$developer/Frameworks" \
    -Xlinker -rpath -Xlinker "$developer/usr/lib"
