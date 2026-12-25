# Contributing Guide

This project's public source code is licensed under AGPL-3.0. Contributors must confirm they have the right to submit their contributions and preserve existing copyright notices and author attributions.

- First, describe your device model, OS version, Root / Zygisk environment, and reproduction steps; redact sensitive information such as accounts and serial numbers from logs.
- After modifying Shell or WebUI files, run all tests listed in the README, then run `bash build.sh`.
- Do not treat the source code ZIP as a flashable module, and do not label host-side simulation results as real-device verification.
- When supplying Zygisk source code, provide the exact source matching the existing binaries, its license, a working NDK version, build steps, and verification methods; do not claim unrelated repositories as its source.
- **Priority TODOs:** matching Zygisk source code and licensing, native builds, real-device compatibility, and security boundary testing.

